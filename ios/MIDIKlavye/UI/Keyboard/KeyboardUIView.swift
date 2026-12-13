import UIKit
import MIDICore

/// Çoklu dokunuşlu piyano klavyesi. Her parmak ayrı nota tutar; parmak kaydırılınca glissando.
final class KeyboardUIView: UIView {
    var onNoteOn: ((Int, Float) -> Int32)?
    var onNoteOff: ((Int32) -> Void)?
    var pressed: Set<Int> = [] {
        didSet { if pressed != oldValue { setNeedsDisplay() } }
    }

    private var startNote = 60
    private var keyWidth: CGFloat = 56
    private var rows = 1
    private var labels: NoteLabelStyle = .letter
    private var velocityMode: VelocityMode = .position

    private struct Key {
        let note: Int
        let rect: CGRect
        let black: Bool
    }
    private var keys: [Key] = []
    private var feltRects: [CGRect] = []
    private var builtSize: CGSize = .zero
    private var touchMap: [ObjectIdentifier: (key: Int32, note: Int)] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isOpaque = true
        backgroundColor = UIColor(hex: 0x0B0B0D)
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityLabel = String(localized: "Keyboard")
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    func configure(startNote: Int, keyWidth: CGFloat, rows: Int, labels: NoteLabelStyle, velocityMode: VelocityMode) {
        let changed = startNote != self.startNote || keyWidth != self.keyWidth || rows != self.rows || labels != self.labels
        self.velocityMode = velocityMode
        guard changed else { return }
        self.startNote = startNote
        self.keyWidth = keyWidth
        self.rows = max(1, min(2, rows))
        self.labels = labels
        rebuild()
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != builtSize {
            rebuild()
            setNeedsDisplay()
        }
    }

    private func rebuild() {
        builtSize = bounds.size
        keys.removeAll()
        feltRects.removeAll()
        guard bounds.width > 10, bounds.height > 10 else { return }
        let felt: CGFloat = 7
        let gap: CGFloat = 10
        let rowH = (bounds.height - CGFloat(rows) * felt - CGFloat(rows - 1) * gap) / CGFloat(rows)
        let whites = max(7, Int(bounds.width / keyWidth))
        let ww = bounds.width / CGFloat(whites)
        var note = startNote
        for r in 0..<rows {
            let fromTop = rows - 1 - r   // en pes sıra altta
            let top = CGFloat(fromTop) * (rowH + felt + gap)
            feltRects.append(CGRect(x: 0, y: top, width: bounds.width, height: felt))
            let y = top + felt
            var w = 0
            while w < whites && note <= 127 {
                if Theory.isBlack(note) {
                    let bw = ww * 0.6
                    keys.append(Key(note: note, rect: CGRect(x: CGFloat(w) * ww - bw / 2, y: y, width: bw, height: rowH * 0.62), black: true))
                } else {
                    keys.append(Key(note: note, rect: CGRect(x: CGFloat(w) * ww, y: y, width: ww, height: rowH), black: false))
                    w += 1
                }
                note += 1
            }
            if Theory.isBlack(note) { note += 1 }
        }
    }

    // MARK: Dokunuş

    private func key(at p: CGPoint) -> Key? {
        keys.first { $0.black && $0.rect.contains(p) } ?? keys.first { !$0.black && $0.rect.contains(p) }
    }

    private func velocity(_ t: UITouch, _ k: Key) -> Float {
        if t.type == .pencil, t.maximumPossibleForce > 0 {
            return min(1, max(0.15, 0.15 + Float(t.force / t.maximumPossibleForce) * 0.85))
        }
        switch velocityMode {
        case .fixed:
            return 0.8
        case .touchSize:
            return min(1, max(0.25, (Float(t.majorRadius) - 12) / 30))
        case .position:
            let y = Float((t.location(in: self).y - k.rect.minY) / k.rect.height)
            return min(1, max(0.2, 0.35 + y * 0.65))
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let k = key(at: t.location(in: self)) else { continue }
            let id = onNoteOn?(k.note, velocity(t, k)) ?? 0
            touchMap[ObjectIdentifier(t)] = (id, k.note)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let oid = ObjectIdentifier(t)
            let k = key(at: t.location(in: self))
            let current = touchMap[oid]
            if k?.note == current?.note { continue }
            if let current {
                onNoteOff?(current.key)
                touchMap[oid] = nil
            }
            if let k {
                let id = onNoteOn?(k.note, velocity(t, k)) ?? 0
                touchMap[oid] = (id, k.note)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }

    private func end(_ touches: Set<UITouch>) {
        for t in touches {
            if let current = touchMap.removeValue(forKey: ObjectIdentifier(t)) { onNoteOff?(current.key) }
        }
    }

    // MARK: Çizim

    private static func gradient(_ colors: [UIColor], _ locations: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: locations)!
    }

    private static let whiteUp = gradient(
        [UIColor(hex: 0xCFCFC8), UIColor(hex: 0xFAFAF6), UIColor(hex: 0xF4F4EE), UIColor(hex: 0xE6E6DE)],
        [0, 0.05, 0.85, 1])
    private static let whiteDown = gradient(
        [UIColor(hex: 0x9C9C95), UIColor(hex: 0xD9D9D2), UIColor(hex: 0xE9E9E3), UIColor(hex: 0xE2E2DB)],
        [0, 0.09, 0.6, 1])
    private static let blackFaceUp = gradient(
        [UIColor(hex: 0x111113), UIColor(hex: 0x26262A), UIColor(hex: 0x1B1B1E)], [0, 0.75, 1])
    private static let blackFaceDown = gradient(
        [UIColor(hex: 0x050506), UIColor(hex: 0x18181B), UIColor(hex: 0x141416)], [0, 0.8, 1])
    private static let blackSlope = gradient(
        [UIColor(hex: 0x4A4A50), UIColor(hex: 0x202023)], [0, 1])
    private static let gloss = gradient(
        [UIColor(white: 1, alpha: 0.0), UIColor(white: 1, alpha: 0.13), UIColor(white: 1, alpha: 0.0)], [0.05, 0.25, 0.5])
    private static let felt = gradient(
        [UIColor(hex: 0x4E0C14), UIColor(hex: 0x8A1A27), UIColor(hex: 0x5E0F18)], [0, 0.5, 1])
    private static let pressShadow = gradient(
        [UIColor(white: 0, alpha: 0.28), UIColor(white: 0, alpha: 0)], [0, 1])

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        UIColor(hex: 0x0B0B0D).setFill()
        ctx.fill(bounds)
        for f in feltRects {
            ctx.saveGState()
            ctx.clip(to: f)
            ctx.drawLinearGradient(Self.felt, start: CGPoint(x: 0, y: f.minY), end: CGPoint(x: 0, y: f.maxY), options: [])
            ctx.restoreGState()
        }
        for k in keys where !k.black { drawWhite(ctx, k, down: pressed.contains(k.note)) }
        for k in keys where k.black { drawBlack(ctx, k, down: pressed.contains(k.note)) }
    }

    private func drawWhite(_ ctx: CGContext, _ k: Key, down: Bool) {
        let r = k.rect.insetBy(dx: 0.6, dy: 0)
        let path = UIBezierPath(roundedRect: r, byRoundingCorners: [.bottomLeft, .bottomRight],
                                cornerRadii: CGSize(width: 5, height: 5))
        ctx.saveGState()
        path.addClip()
        ctx.drawLinearGradient(down ? Self.whiteDown : Self.whiteUp,
                               start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [])
        let lipH = max(6, r.height * 0.045)
        if !down {
            // ön dudak: tuşun kalınlığı
            ctx.setFillColor(UIColor(white: 0, alpha: 0.12).cgColor)
            ctx.fill(CGRect(x: r.minX, y: r.maxY - lipH, width: r.width, height: lipH))
            ctx.setFillColor(UIColor(white: 1, alpha: 0.8).cgColor)
            ctx.fill(CGRect(x: r.minX, y: r.maxY - lipH, width: r.width, height: 1))
        } else {
            // basılı: üstte komşu tuşların gölgesi, hafif sıcak renk
            ctx.drawLinearGradient(Self.pressShadow, start: CGPoint(x: 0, y: r.minY), end: CGPoint(x: 0, y: r.minY + r.height * 0.18), options: [])
            ctx.setFillColor(UIColor(hex: 0xFF8A2A, alpha: 0.10).cgColor)
            ctx.fill(r)
        }
        ctx.setFillColor(UIColor(white: 1, alpha: 0.75).cgColor)
        ctx.fill(CGRect(x: r.minX, y: r.minY, width: 1, height: r.height))
        ctx.setFillColor(UIColor(white: 0, alpha: 0.2).cgColor)
        ctx.fill(CGRect(x: r.maxX - 1.5, y: r.minY, width: 1.5, height: r.height))
        ctx.restoreGState()

        if labels != .none {
            let text = Theory.name(k.note, style: labels, octave: k.note % 12 == 0)
            drawLabel(text, centerX: r.midX, bottom: r.maxY - lipH - 5, size: min(12, r.width * 0.3),
                      color: k.note % 12 == 0 ? UIColor(hex: 0x6B6B66) : UIColor(hex: 0x9A9A94))
        }
    }

    private func drawBlack(_ ctx: CGContext, _ k: Key, down: Bool) {
        let r = k.rect
        let body = UIBezierPath(roundedRect: r, byRoundingCorners: [.bottomLeft, .bottomRight],
                                cornerRadii: CGSize(width: 3, height: 3))
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 1.5, height: down ? 1.5 : 3.5), blur: down ? 3 : 6,
                      color: UIColor(white: 0, alpha: 0.65).cgColor)
        UIColor(hex: 0x09090A).setFill()
        body.fill()
        ctx.restoreGState()

        let faceH = r.height * (down ? 0.95 : 0.86)
        let face = CGRect(x: r.minX + r.width * 0.1, y: r.minY, width: r.width * 0.8, height: faceH)
        let slope = CGRect(x: r.minX + 1, y: face.maxY, width: r.width - 2, height: max(0, r.maxY - face.maxY - 1))
        ctx.saveGState()
        ctx.clip(to: slope)
        ctx.drawLinearGradient(Self.blackSlope, start: CGPoint(x: 0, y: slope.minY), end: CGPoint(x: 0, y: slope.maxY), options: [])
        ctx.restoreGState()

        ctx.saveGState()
        UIBezierPath(roundedRect: face, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: 2, height: 2)).addClip()
        ctx.drawLinearGradient(down ? Self.blackFaceDown : Self.blackFaceUp,
                               start: CGPoint(x: 0, y: face.minY), end: CGPoint(x: 0, y: face.maxY), options: [])
        ctx.drawLinearGradient(Self.gloss, start: CGPoint(x: face.minX, y: 0), end: CGPoint(x: face.maxX, y: 0), options: [])
        if down {
            ctx.setFillColor(UIColor(hex: 0xFF8A2A, alpha: 0.16).cgColor)
            ctx.fill(face)
        }
        ctx.restoreGState()

        if labels != .none {
            drawLabel(Theory.name(k.note, style: labels, octave: false), centerX: r.midX, bottom: face.maxY - 5,
                      size: min(9, r.width * 0.3), color: UIColor(white: 0.62, alpha: 1))
        }
    }

    private func drawLabel(_ text: String, centerX: CGFloat, bottom: CGFloat, size: CGFloat, color: UIColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: max(7, size), weight: .semibold),
            .foregroundColor: color,
        ]
        let s = text as NSString
        let sz = s.size(withAttributes: attrs)
        s.draw(at: CGPoint(x: centerX - sz.width / 2, y: bottom - sz.height), withAttributes: attrs)
    }
}
