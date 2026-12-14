import UIKit
import MIDICore

/// Arkadan aydınlatmalı tek pad (silikon difüzör görünümü)
final class PadLightView: UIView {
    private let face = CAGradientLayer()
    private let gloss = CAGradientLayer()
    private let flashLayer = CALayer()
    private let label = UILabel()
    private(set) var color: UIColor = .white
    private var level: CGFloat = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerCurve = .continuous
        face.type = .radial
        face.startPoint = CGPoint(x: 0.5, y: 0.42)
        face.endPoint = CGPoint(x: 1.25, y: 1.25)
        face.cornerCurve = .continuous
        layer.addSublayer(face)
        gloss.colors = [UIColor.white.withAlphaComponent(0.28).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        gloss.startPoint = CGPoint(x: 0.5, y: 0)
        gloss.endPoint = CGPoint(x: 0.5, y: 0.55)
        gloss.cornerCurve = .continuous
        layer.addSublayer(gloss)
        flashLayer.backgroundColor = UIColor.white.cgColor
        flashLayer.opacity = 0
        flashLayer.cornerCurve = .continuous
        layer.addSublayer(flashLayer)
        label.font = .systemFont(ofSize: 10, weight: .heavy)
        label.numberOfLines = 2
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        addSubview(label)
        layer.shadowOffset = .zero
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let r = min(bounds.width, bounds.height) * 0.16
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for l in [face, gloss, flashLayer] { l.frame = bounds; l.cornerRadius = r }
        gloss.frame = bounds.insetBy(dx: 2, dy: 2)
        layer.cornerRadius = r
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: r).cgPath
        CATransaction.commit()
        label.frame = bounds.insetBy(dx: 3, dy: 3)
        label.isHidden = bounds.width < 34
    }

    func setColor(_ c: UIColor, label text: String) {
        color = c
        label.text = text.uppercased()
        level = -1
    }

    /// 0 = sönük, 1 = tam parlak
    func setLevel(_ l: CGFloat) {
        let l = min(max(l, 0), 1)
        guard abs(l - level) > 0.004 else { return }
        level = l
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let lit = color.mixed(with: .white, amount: 0.25 + l * 0.35).withBrightnessScale(0.32 + l * 0.68)
        let edge = color.withBrightnessScale(0.22 + l * 0.78)
        face.colors = [lit.cgColor, edge.cgColor]
        gloss.opacity = Float(0.35 + l * 0.65)
        layer.shadowColor = color.cgColor
        layer.shadowRadius = 4 + l * 14
        layer.shadowOpacity = Float(l * l * 0.95)
        label.textColor = UIColor.black.withAlphaComponent(0.25 + l * 0.35)
        CATransaction.commit()
    }

    func flash(_ strength: CGFloat) {
        flashLayer.removeAllAnimations()
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 0.25 + strength * 0.5
        a.toValue = 0
        a.duration = 0.35
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        flashLayer.add(a, forKey: "flash")
        let s = CABasicAnimation(keyPath: "transform.scale")
        s.fromValue = 0.94
        s.toValue = 1
        s.duration = 0.18
        layer.add(s, forKey: "press")
    }
}

/// 8×8 soundpad ızgarası. Tüm dokunuşları tek yerden yönetir; ışıkları ekran yenileme hızında ritme göre günceller.
final class SoundpadGridUIView: UIView {
    var onTap: ((Int, Int, Float) -> Void)?   // sütun, satır, şiddet
    var onRelease: ((Int, Int) -> Void)?
    var onEdit: ((Int, Int) -> Void)?
    var editing = false
    weak var sequencer: Sequencer?

    private var cells: [PadLightView] = []    // satır * 8 + sütun
    private var launched: [Int?] = Array(repeating: nil, count: 8)
    private var sounding: [Int?] = Array(repeating: nil, count: 8)
    private var faces: [PadFace] = []
    private var loopPads: [Bool] = Array(repeating: false, count: 64)
    private var link: CADisplayLink?
    private var lastBeat = -1
    private var pulse: CGFloat = 0
    private var downbeat = false
    private var held: [ObjectIdentifier: (cell: PadLightView, col: Int, row: Int)] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        for _ in 0..<64 {
            let c = PadLightView()
            addSubview(c)
            cells.append(c)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate()
        link = nil
        if window != nil {
            let l = CADisplayLink(target: DisplayProxy(self), selector: #selector(DisplayProxy.tick))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    /// Koddan çalınan vuruşlarda da padi parlat
    func flashPad(column: Int, row: Int, strength: CGFloat = 0.9) {
        let i = row * 8 + column
        guard cells.indices.contains(i) else { return }
        cells[i].flash(strength)
    }

    func configure(faces: [PadFace], loopPads: [Bool], launched: [Int?], sounding: [Int?], editing: Bool) {
        self.launched = launched
        self.sounding = sounding
        self.loopPads = loopPads
        self.editing = editing
        guard faces != self.faces else { return }
        self.faces = faces
        for (i, f) in faces.enumerated() where i < cells.count {
            cells[i].setColor(PadColors.column(f.color), label: f.label)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap = max(4, bounds.width * 0.016)
        let w = (bounds.width - gap * 7) / 8
        let h = (bounds.height - gap * 7) / 8
        for r in 0..<8 {
            for c in 0..<8 {
                cells[r * 8 + c].frame = CGRect(x: CGFloat(c) * (w + gap), y: CGFloat(r) * (h + gap), width: w, height: h)
            }
        }
    }

    fileprivate func tick() {
        let st = sequencer?.state
        if let st, st.running {
            let beat = st.step / 4
            if beat != lastBeat {
                lastBeat = beat
                pulse = 1
                downbeat = st.step % 16 < 4
            }
        } else {
            lastBeat = -1
        }
        pulse *= 0.86
        let t = CACurrentMediaTime()
        let blink = CGFloat(0.5 + 0.5 * sin(t * 2 * .pi * 3.5))
        let pressed = Set(held.values.map { ObjectIdentifier($0.cell) })
        for r in 0..<8 {
            for c in 0..<8 {
                let cell = cells[r * 8 + c]
                let i = r * 8 + c
                let face = i < faces.count ? faces[i] : nil
                var level: CGFloat = face?.empty == true ? 0.04 : 0.24
                if editing { level = face?.empty == true ? 0.1 : 0.42 }
                if loopPads[i] {
                    let isLaunched = launched[c] == r
                    let isSounding = sounding[c] == r
                    if isLaunched && isSounding {
                        level = 0.78 + pulse * (downbeat ? 0.22 : 0.14)
                    } else if isLaunched {
                        level = 0.35 + blink * 0.6          // sırada: yanıp söner
                    } else if isSounding {
                        level = 0.3 + blink * 0.45          // duracak
                    }
                }
                if pressed.contains(ObjectIdentifier(cell)) && face?.empty != true { level = 1 }
                cell.setLevel(level)
            }
        }
    }

    private func cellAt(_ p: CGPoint) -> (Int, Int, PadLightView)? {
        for (i, cell) in cells.enumerated() where cell.frame.insetBy(dx: -2, dy: -2).contains(p) {
            return (i % 8, i / 8, cell)
        }
        return nil
    }

    private func velocity(_ t: UITouch, _ cell: PadLightView) -> Float {
        if t.type == .pencil, t.maximumPossibleForce > 0 {
            return min(1, max(0.25, Float(t.force / t.maximumPossibleForce)))
        }
        let p = t.location(in: cell)
        let dx = (p.x - cell.bounds.midX) / (cell.bounds.width / 2)
        let dy = (p.y - cell.bounds.midY) / (cell.bounds.height / 2)
        return min(1, max(0.45, 1 - Float(hypot(dx, dy)) * 0.4))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let (c, r, cell) = cellAt(t.location(in: self)) else { continue }
            if editing {
                cell.flash(0.6)
                onEdit?(c, r)
                continue
            }
            let face = r * 8 + c < faces.count ? faces[r * 8 + c] : nil
            if face?.empty == true { continue }
            let v = velocity(t, cell)
            cell.flash(CGFloat(v))
            held[ObjectIdentifier(t)] = (cell, c, r)
            onTap?(c, r, v)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }
    private func end(_ touches: Set<UITouch>) {
        for t in touches {
            if let h = held.removeValue(forKey: ObjectIdentifier(t)) { onRelease?(h.col, h.row) }
        }
    }
}

/// CADisplayLink görünümü güçlü tutmasın
private final class DisplayProxy {
    weak var view: SoundpadGridUIView?
    init(_ v: SoundpadGridUIView) { view = v }
    @objc func tick() { view?.tick() }
}

extension UIColor {
    func withBrightnessScale(_ k: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * k, green: g * k, blue: b * k, alpha: a)
    }

    func mixed(with o: UIColor, amount t: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        o.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r + (r2 - r) * t, green: g + (g2 - g) * t, blue: b + (b2 - b) * t, alpha: a)
    }
}
