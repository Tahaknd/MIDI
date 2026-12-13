import UIKit
import MIDICore

/// Pad ızgarası: tüm dokunuşları tek yerde yönetir (çoklu parmak, aynı anda birden fazla pad)
final class PadGridUIView: UIView {
    var onDown: ((Int, Float) -> AppState.PadHit?)?
    var onUp: ((AppState.PadHit) -> Void)?
    var onEdit: ((Int) -> Void)?
    var editing = false {
        didSet { cells.forEach { $0.editing = editing } }
    }

    private var cells: [PadCellView] = []
    private var pads: [Pad] = []
    private var labels: [String] = []
    private var style: PadStyle = .rubber
    private var layout: PadLayout = .fourByFour
    private var bank = 0
    private var velocityMode: VelocityMode = .position
    private var activeTouches: [ObjectIdentifier: (hit: AppState.PadHit, cell: PadCellView)] = [:]
    #if DEBUG
    private var debugPressApplied = false
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    func configure(pads: [Pad], labels: [String], style: PadStyle, layout: PadLayout, bank: Int, velocityMode: VelocityMode) {
        let changed = pads != self.pads || labels != self.labels || style != self.style || layout != self.layout || bank != self.bank
        self.velocityMode = velocityMode
        guard changed else { return }
        self.pads = pads
        self.labels = labels
        self.style = style
        self.layout = layout
        self.bank = bank
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 10, bounds.height > 10, !pads.isEmpty else { return }
        let wide = bounds.width / bounds.height > 2.2
        let grid = PadBank.grid(layout: layout, bank: bank, wide: wide)
        let rowsN = grid.count
        let cols = grid[0].count
        let count = rowsN * cols
        while cells.count < count {
            let c = PadCellView()
            c.editing = editing
            addSubview(c)
            cells.append(c)
        }
        for (i, c) in cells.enumerated() { c.isHidden = i >= count }

        let dense = layout == .eightByEight
        let gap: CGFloat = dense ? 7 : 14
        let cw = (bounds.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
        let ch = (bounds.height - gap * CGFloat(rowsN - 1)) / CGFloat(rowsN)
        for (r, row) in grid.enumerated() {
            for (c, idx) in row.enumerated() {
                let cell = cells[r * cols + c]
                cell.transform = .identity
                cell.frame = CGRect(x: CGFloat(c) * (cw + gap), y: CGFloat(r) * (ch + gap), width: cw, height: ch)
                cell.index = idx
                let pad = pads[idx]
                cell.apply(style: style, color: Palette.pad(pad.color), number: PadBank.label(idx),
                           name: idx < labels.count ? labels[idx] : "", dense: dense)
            }
        }
        #if DEBUG
        if !debugPressApplied, let list = UserDefaults.standard.string(forKey: "uiPressPads") {
            debugPressApplied = true
            let set = Set(list.split(separator: ",").compactMap { Int($0) })
            for c in cells where !c.isHidden && set.contains(c.index) {
                c.press(velocity: 0.9, at: CGPoint(x: c.bounds.midX, y: c.bounds.midY))
            }
        }
        #endif
    }

    private func velocity(_ t: UITouch, in cell: PadCellView) -> Float {
        if t.type == .pencil, t.maximumPossibleForce > 0 {
            return min(1, max(0.2, 0.2 + Float(t.force / t.maximumPossibleForce) * 0.8))
        }
        switch velocityMode {
        case .fixed:
            return 0.9
        case .touchSize:
            return min(1, max(0.3, (Float(t.majorRadius) - 12) / 28))
        case .position:
            // gerçek pad gibi: merkeze yakın vuruş daha güçlü
            let p = t.location(in: cell)
            let dx = (p.x - cell.bounds.midX) / (cell.bounds.width / 2)
            let dy = (p.y - cell.bounds.midY) / (cell.bounds.height / 2)
            return min(1, max(0.35, 1 - Float(hypot(dx, dy)) * 0.45))
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            guard let cell = cells.first(where: { !$0.isHidden && $0.frame.contains(p) }) else { continue }
            if editing {
                onEdit?(cell.index)
                continue
            }
            let vel = velocity(t, in: cell)
            guard let hit = onDown?(cell.index, vel) else { continue }
            activeTouches[ObjectIdentifier(t)] = (hit, cell)
            cell.press(velocity: vel, at: t.location(in: cell))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }

    private func end(_ touches: Set<UITouch>) {
        for t in touches {
            guard let entry = activeTouches.removeValue(forKey: ObjectIdentifier(t)) else { continue }
            onUp?(entry.hit)
            if !activeTouches.values.contains(where: { $0.cell === entry.cell }) { entry.cell.release() }
        }
    }
}
