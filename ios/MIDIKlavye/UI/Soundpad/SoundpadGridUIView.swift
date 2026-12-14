import UIKit
import MIDICore

/// Tek pad. Görünüm stile göre değişir: silikon difüzör, arcade buton (krom kapak + ışıklı şeffaf halka), ızgara, neon, düz.
final class PadLightView: UIView {
    // silikon / ızgara / neon / düz
    private let face = CAGradientLayer()
    private let gloss = CAGradientLayer()
    private let flashLayer = CALayer()
    // arcade
    private let arcade = CALayer()
    private let socket = CAShapeLayer()       // gövdedeki delik + gölge
    private let ringFill = CAShapeLayer()     // halkanın ışığı
    private let ringFacets = CAGradientLayer()// şeffaf akrilik faset yansımaları
    private let ringFacetsMask = CAShapeLayer()
    private let ringEdge = CAShapeLayer()
    private let cap = CALayer()               // basınca içeri giren parça
    private let capMetal = CAGradientLayer()
    private let capMask = CAShapeLayer()
    private let capTint = CAShapeLayer()      // halkadan kapağa vuran renk
    private let capShine = CAGradientLayer()
    private let capShineMask = CAShapeLayer()
    private let capRim = CAShapeLayer()

    private let label = UILabel()
    private(set) var color: UIColor = .white
    private(set) var style: PadStyle = .rubber
    private var level: CGFloat = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerCurve = .continuous
        face.type = .radial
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
        setUpArcade()
        layer.addSublayer(arcade)
        label.font = .systemFont(ofSize: 10, weight: .heavy)
        label.numberOfLines = 2
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        addSubview(label)
        layer.shadowOffset = .zero
        applyStyleVisibility()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setUpArcade() {
        socket.fillColor = UIColor(white: 0.02, alpha: 1).cgColor
        socket.shadowColor = UIColor.black.cgColor
        socket.shadowOpacity = 0.9
        socket.shadowRadius = 3
        socket.shadowOffset = CGSize(width: 0, height: 2)
        arcade.addSublayer(socket)
        arcade.addSublayer(ringFill)
        ringFacets.type = .conic
        ringFacets.startPoint = CGPoint(x: 0.5, y: 0.5)
        ringFacets.endPoint = CGPoint(x: 0.5, y: 0)
        var cols: [CGColor] = []
        for i in 0..<25 {   // 24 faset: sırayla açık / koyu
            let a: CGFloat = i % 2 == 0 ? 0.3 : 0.03
            let top = 1 - abs(CGFloat(i) / 24 - 0.5) * 0.9  // üstten gelen ışık
            cols.append(UIColor.white.withAlphaComponent(a * top).cgColor)
        }
        ringFacets.colors = cols
        ringFacetsMask.fillRule = .evenOdd
        ringFacets.mask = ringFacetsMask
        arcade.addSublayer(ringFacets)
        ringEdge.fillColor = UIColor.clear.cgColor
        ringEdge.strokeColor = UIColor.white.withAlphaComponent(0.35).cgColor
        ringEdge.lineWidth = 0.8
        arcade.addSublayer(ringEdge)

        capMetal.type = .axial
        capMetal.startPoint = CGPoint(x: 0.2, y: 0)
        capMetal.endPoint = CGPoint(x: 0.8, y: 1)
        capMetal.colors = [0xF7F8FA, 0xC9CBD0, 0x8E9096, 0xB9BBC1, 0xE4E5E8, 0x6F7177].map { UIColor(hex: $0).cgColor }
        capMetal.locations = [0, 0.28, 0.5, 0.66, 0.82, 1]
        capMetal.mask = capMask
        cap.addSublayer(capMetal)
        cap.addSublayer(capTint)
        capShine.type = .radial
        capShine.startPoint = CGPoint(x: 0.36, y: 0.3)
        capShine.endPoint = CGPoint(x: 0.95, y: 0.95)
        capShine.colors = [UIColor.white.withAlphaComponent(0.6).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        capShine.locations = [0, 0.45]
        capShine.mask = capShineMask
        cap.addSublayer(capShine)
        capRim.fillColor = UIColor.clear.cgColor
        capRim.strokeColor = UIColor(white: 0.25, alpha: 0.9).cgColor
        cap.addSublayer(capRim)
        cap.shadowColor = UIColor.black.cgColor
        cap.shadowOpacity = 0.55
        cap.shadowRadius = 2.5
        cap.shadowOffset = CGSize(width: 0, height: 1.5)
        arcade.addSublayer(cap)
    }

    func setStyle(_ s: PadStyle) {
        guard s != style else { return }
        style = s
        applyStyleVisibility()
        setNeedsLayout()
        level = -1
    }

    private func applyStyleVisibility() {
        let isArcade = style == .arcade
        arcade.isHidden = !isArcade
        face.isHidden = isArcade
        gloss.isHidden = isArcade || style == .flat || style == .neon
        flashLayer.isHidden = isArcade
        layer.borderWidth = style == .neon ? 1.6 : 0
        face.type = style == .flat ? .axial : .radial
        face.startPoint = style == .flat ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0.5, y: 0.42)
        face.endPoint = style == .flat ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 1.25, y: 1.25)
    }

    private var cornerFactor: CGFloat {
        switch style {
        case .grid: return 0.07
        case .flat: return 0.12
        case .neon: return 0.2
        default: return 0.16
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if style == .arcade {
            layer.cornerRadius = 0
            arcade.frame = bounds
            let d = min(bounds.width, bounds.height) * 0.96
            let outer = CGRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
            let capD = d * 0.7
            let inner = outer.insetBy(dx: (d - capD) / 2, dy: (d - capD) / 2)
            let outerPath = UIBezierPath(ovalIn: outer)
            socket.path = UIBezierPath(ovalIn: outer.insetBy(dx: -1, dy: -1)).cgPath
            let ring = UIBezierPath(ovalIn: outer)
            ring.append(UIBezierPath(ovalIn: inner.insetBy(dx: 1, dy: 1)))
            ringFill.path = ring.cgPath
            ringFill.fillRule = .evenOdd
            ringFacets.frame = bounds
            ringFacetsMask.path = ring.cgPath
            ringEdge.path = outerPath.cgPath
            cap.frame = inner
            let local = CGRect(origin: .zero, size: inner.size)
            for l in [capMetal, capShine] { l.frame = local }
            capMask.path = UIBezierPath(ovalIn: local).cgPath
            capShineMask.path = UIBezierPath(ovalIn: local.insetBy(dx: capD * 0.06, dy: capD * 0.06)).cgPath
            capTint.path = UIBezierPath(ovalIn: local).cgPath
            capRim.path = UIBezierPath(ovalIn: local.insetBy(dx: 0.75, dy: 0.75)).cgPath
            capRim.lineWidth = max(1, capD * 0.03)
            cap.shadowPath = UIBezierPath(ovalIn: local).cgPath
            layer.shadowPath = outerPath.cgPath
            label.frame = inner.insetBy(dx: capD * 0.12, dy: capD * 0.18)
            label.isHidden = capD < 34
        } else {
            let r = min(bounds.width, bounds.height) * cornerFactor
            for l in [face, gloss, flashLayer] { l.frame = bounds; l.cornerRadius = r }
            gloss.frame = bounds.insetBy(dx: 2, dy: 2)
            layer.cornerRadius = r
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: r).cgPath
            label.frame = bounds.insetBy(dx: 3, dy: 3)
            label.isHidden = bounds.width < 34
        }
        CATransaction.commit()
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
        layer.shadowColor = color.cgColor
        switch style {
        case .arcade:
            // sönükken şeffaf akrilik (hafif renk), yanınca halka renkle dolar ve etrafa ışık saçar
            let glow = color.mixed(with: .white, amount: 0.08 + l * 0.22)
            ringFill.fillColor = glow.withAlphaComponent(0.05 + l * l * 0.95).cgColor
            ringFacets.opacity = Float(0.75 - l * 0.45)
            ringEdge.strokeColor = (l > 0.5 ? glow : UIColor.white).withAlphaComponent(0.22 + l * 0.5).cgColor
            capTint.fillColor = color.withAlphaComponent(l * l * 0.16).cgColor
            layer.shadowRadius = 3 + l * 18
            layer.shadowOpacity = Float(l * l)
            label.textColor = UIColor(white: 0.12, alpha: 0.55)
        case .neon:
            face.colors = [color.withBrightnessScale(0.08 + l * 0.5).cgColor, UIColor(white: 0.03, alpha: 1).cgColor]
            layer.borderColor = color.withBrightnessScale(0.35 + l * 0.65).cgColor
            layer.shadowRadius = 3 + l * 14
            layer.shadowOpacity = Float(0.15 + l * 0.85)
            label.textColor = color.mixed(with: .white, amount: l * 0.6).withBrightnessScale(0.5 + l * 0.5)
        case .flat:
            let c = color.withBrightnessScale(0.3 + l * 0.7)
            face.colors = [c.cgColor, c.cgColor]
            layer.shadowRadius = 2 + l * 8
            layer.shadowOpacity = Float(l * l * 0.7)
            label.textColor = UIColor.black.withAlphaComponent(0.3 + l * 0.3)
        default:
            let lit = color.mixed(with: .white, amount: 0.25 + l * 0.35).withBrightnessScale(0.32 + l * 0.68)
            let edge = color.withBrightnessScale(0.22 + l * 0.78)
            face.colors = [lit.cgColor, edge.cgColor]
            gloss.opacity = Float(0.35 + l * 0.65)
            layer.shadowRadius = 4 + l * 14
            layer.shadowOpacity = Float(l * l * 0.95)
            label.textColor = UIColor.black.withAlphaComponent(0.25 + l * 0.35)
        }
        CATransaction.commit()
    }

    private var held = false
    /// Arcade: parmak üstündeyken kapak içeride kalır
    func setHeld(_ h: Bool) {
        guard h != held else { return }
        held = h
        guard style == .arcade else { return }
        CATransaction.begin(); CATransaction.setDisableActions(!h)
        CATransaction.setAnimationDuration(0.05)
        cap.transform = h ? CATransform3DMakeScale(0.92, 0.92, 1) : CATransform3DIdentity
        cap.shadowOpacity = h ? 0.25 : 0.55
        CATransaction.commit()
    }

    func flash(_ strength: CGFloat) {
        if style == .arcade {
            // kapak mekanik olarak içeri girer, halka parlar
            let s = CABasicAnimation(keyPath: "transform.scale")
            s.fromValue = 0.9
            s.toValue = 1
            s.duration = 0.16
            s.timingFunction = CAMediaTimingFunction(name: .easeOut)
            cap.add(s, forKey: "press")
            let g = CABasicAnimation(keyPath: "shadowRadius")
            g.fromValue = 8 + strength * 18
            g.toValue = layer.shadowRadius
            g.duration = 0.35
            layer.add(g, forKey: "glow")
            return
        }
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

    func configure(faces: [PadFace], loopPads: [Bool], launched: [Int?], sounding: [Int?], editing: Bool,
                   style: PadStyle = .rubber) {
        for c in cells { c.setStyle(style) }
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
                let isHeld = pressed.contains(ObjectIdentifier(cell)) && face?.empty != true
                if isHeld { level = 1 }
                cell.setHeld(isHeld)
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
