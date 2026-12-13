import UIKit
import MIDICore

extension UIColor {
    func mixed(with other: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }
}

/// Tek bir pad: katmanlarla çizilir (taban, nokta dokusu, arka ışık, LED çerçeve, dalga)
final class PadCellView: UIView {
    var index = 0
    var editing = false { didSet { editBorder.isHidden = !editing } }

    private let base = CAGradientLayer()
    private let dots = CALayer()
    private let glow = CAGradientLayer()
    private let highlight = CALayer()
    private let rippleHost = CALayer()
    private let ring = CAShapeLayer()
    private let editBorder = CAShapeLayer()
    private let numberLabel = UILabel()
    private let nameLabel = UILabel()

    private var style: PadStyle = .rubber
    private var color: UIColor = .red
    private var dense = false
    private var isDown = false

    static let dotPattern: UIColor = {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 7, height: 7)).image { r in
            UIColor(white: 1, alpha: 0.08).setFill()
            r.cgContext.fillEllipse(in: CGRect(x: 3.0, y: 3.3, width: 2.3, height: 2.3))
            UIColor(white: 0, alpha: 0.5).setFill()
            r.cgContext.fillEllipse(in: CGRect(x: 2.3, y: 2.3, width: 2.3, height: 2.3))
        }
        return UIColor(patternImage: img)
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.addSublayer(ring)
        layer.addSublayer(base)
        base.addSublayer(dots)
        base.addSublayer(glow)
        base.addSublayer(highlight)
        base.addSublayer(rippleHost)
        base.masksToBounds = true
        rippleHost.masksToBounds = true
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.55)
        glow.endPoint = CGPoint(x: 1.15, y: 1.2)
        glow.opacity = 0
        dots.backgroundColor = PadCellView.dotPattern.cgColor
        ring.fillColor = UIColor.clear.cgColor
        editBorder.fillColor = UIColor.clear.cgColor
        editBorder.strokeColor = UIColor(white: 1, alpha: 0.7).cgColor
        editBorder.lineWidth = 2
        editBorder.lineDashPattern = [6, 4]
        editBorder.isHidden = true
        layer.addSublayer(editBorder)
        for l in [numberLabel, nameLabel] {
            l.layer.shadowColor = UIColor.black.cgColor
            l.layer.shadowOpacity = 0.6
            l.layer.shadowRadius = 0
            l.layer.shadowOffset = CGSize(width: 0, height: 1)
            addSubview(l)
        }
        nameLabel.numberOfLines = 2
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.6
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    func apply(style: PadStyle, color: UIColor, number: String, name: String, dense: Bool) {
        self.style = style
        self.color = color
        self.dense = dense
        numberLabel.text = number
        nameLabel.text = name
        accessibilityLabel = "\(number) \(name)"
        numberLabel.font = .systemFont(ofSize: dense ? 8 : 10, weight: .heavy)
        nameLabel.font = .systemFont(ofSize: dense ? 10 : 13, weight: .bold)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        updateAppearance()
        CATransaction.commit()
        setNeedsLayout()
    }

    private var radius: CGFloat {
        switch style {
        case .rubber: return dense ? 6 : 9
        case .grid: return dense ? 3 : 5
        case .neon: return dense ? 7 : 12
        case .flat: return dense ? 8 : 14
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = bounds
        base.cornerRadius = radius
        dots.frame = bounds
        glow.frame = bounds
        rippleHost.frame = bounds
        highlight.frame = CGRect(x: radius / 2, y: 1, width: bounds.width - radius, height: 1)
        let ringInset: CGFloat = style == .neon ? 1 : -3.5
        ring.path = UIBezierPath(roundedRect: bounds.insetBy(dx: ringInset, dy: ringInset),
                                 cornerRadius: radius - ringInset).cgPath
        editBorder.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 5), cornerRadius: max(2, radius - 4)).cgPath
        CATransaction.commit()
        let pad: CGFloat = dense ? 4 : 9
        numberLabel.frame = CGRect(x: pad, y: pad - 2, width: bounds.width - pad * 2, height: 14)
        let nameH: CGFloat = dense ? 26 : 34
        nameLabel.frame = CGRect(x: pad, y: bounds.height - nameH - pad + 2, width: bounds.width - pad * 2, height: nameH)
        nameLabel.textAlignment = .left
    }

    private func updateAppearance() {
        let dark = UIColor(hex: 0x141518)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0
        ring.isHidden = false
        dots.isHidden = true
        highlight.isHidden = true
        glow.colors = [color.cgColor, color.withAlphaComponent(0).cgColor]
        numberLabel.textColor = UIColor(white: 1, alpha: 0.5)
        nameLabel.textColor = UIColor(white: 0.85, alpha: 1)

        switch style {
        case .rubber:
            base.colors = [UIColor(hex: 0x4C4D52).cgColor, UIColor(hex: 0x3B3C41).cgColor, UIColor(hex: 0x303135).cgColor]
            dots.isHidden = false
            highlight.isHidden = false
            highlight.backgroundColor = UIColor(white: 1, alpha: 0.14).cgColor
            ring.strokeColor = (isDown ? color : color.mixed(with: dark, 0.6)).cgColor
            ring.lineWidth = 2.5
            ring.shadowColor = color.cgColor
            ring.shadowOffset = .zero
            layer.shadowOpacity = 0.55
            layer.shadowOffset = CGSize(width: 0, height: isDown ? 1 : 4)
            layer.shadowRadius = isDown ? 2 : 4
            nameLabel.textColor = UIColor(hex: 0xC9CBD1)
        case .grid:
            base.colors = isDown ? [color.cgColor, color.mixed(with: .black, 0.15).cgColor]
                                 : [color.mixed(with: UIColor(hex: 0x19191C), 0.8).cgColor, color.mixed(with: UIColor(hex: 0x111113), 0.84).cgColor]
            ring.strokeColor = UIColor(white: 1, alpha: 0.06).cgColor
            ring.lineWidth = 1
            ring.shadowColor = color.cgColor
            glow.colors = [UIColor(white: 1, alpha: 0.55).cgColor, UIColor(white: 1, alpha: 0).cgColor]
            nameLabel.textColor = isDown ? UIColor(hex: 0x111111) : UIColor(white: 0.85, alpha: 1)
            numberLabel.textColor = isDown ? UIColor(white: 0, alpha: 0.5) : UIColor(white: 1, alpha: 0.45)
        case .neon:
            base.colors = isDown ? [color.mixed(with: UIColor(hex: 0x08080C), 0.6).cgColor, color.mixed(with: UIColor(hex: 0x08080C), 0.7).cgColor]
                                 : [UIColor(hex: 0x0A0A0F).cgColor, UIColor(hex: 0x07070A).cgColor]
            ring.strokeColor = color.cgColor
            ring.lineWidth = 2
            ring.shadowColor = color.cgColor
            ring.shadowOffset = .zero
            ring.shadowOpacity = 0.9
            ring.shadowRadius = isDown ? 18 : 5
            nameLabel.textColor = isDown ? .white : color
            numberLabel.textColor = color.withAlphaComponent(0.6)
        case .flat:
            let c = isDown ? color : color.mixed(with: .black, 0.3)
            base.colors = [c.cgColor, c.mixed(with: .black, 0.18).cgColor]
            ring.isHidden = true
            nameLabel.textColor = .white
        }
    }

    // MARK: Basma / bırakma

    func press(velocity: Float, at point: CGPoint) {
        isDown = true
        let v = CGFloat(velocity)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        updateAppearance()
        glow.removeAllAnimations()
        switch style {
        case .rubber:
            glow.opacity = Float(0.35 + v * 0.5)
            ring.shadowOpacity = 1
            ring.shadowRadius = 6 + 14 * v
            transform = CGAffineTransform(translationX: 0, y: 2).scaledBy(x: 0.985, y: 0.985)
        case .grid:
            glow.opacity = Float(0.3 + v * 0.5)
            layer.shadowColor = color.cgColor
            layer.shadowOpacity = 0.9
            layer.shadowRadius = 8 + 16 * v
            layer.shadowOffset = .zero
        case .neon:
            glow.opacity = Float(0.15 + v * 0.3)
            transform = CGAffineTransform(scaleX: 0.98, y: 0.98)
        case .flat:
            glow.opacity = Float(0.2 + v * 0.4)
            transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
        }
        CATransaction.commit()
        ripple(at: point, velocity: v)
    }

    func release() {
        guard isDown else { return }
        isDown = false
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = glow.presentation()?.opacity ?? glow.opacity
        fade.toValue = 0
        fade.duration = 0.26
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        glow.opacity = 0
        glow.add(fade, forKey: "fade")
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        ring.shadowOpacity = style == .neon ? 0.9 : 0
        updateAppearance()
        CATransaction.commit()
        UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.transform = .identity
        }
    }

    private func ripple(at p: CGPoint, velocity v: CGFloat) {
        let r: CGFloat = 20
        let circle = CAShapeLayer()
        circle.path = UIBezierPath(ovalIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)).cgPath
        circle.position = p
        circle.fillColor = (style == .grid ? UIColor(white: 1, alpha: 0.6) : color.mixed(with: .white, 0.5).withAlphaComponent(0.55)).cgColor
        circle.opacity = 0
        rippleHost.addSublayer(circle)
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.3
        scale.toValue = 7
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Float(0.35 + v * 0.6)
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 0.45
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { circle.removeFromSuperlayer() }
        circle.add(group, forKey: "ripple")
        CATransaction.commit()
    }
}
