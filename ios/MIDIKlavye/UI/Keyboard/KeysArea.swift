import SwiftUI
import MIDICore

struct KeysArea: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 0) {
            if state.settings.showWheels {
                WheelsPanel().frame(width: 96)
            } else {
                WoodPanel().frame(width: 16)
            }
            KeyboardView()
            WoodPanel().frame(width: 16)
        }
    }
}

struct WheelsPanel: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 6) {
                WheelView(value: state.pitchBend, bipolar: true,
                          onChange: { state.setPitchBend($0) },
                          onEnd: { state.releasePitchWheel() })
                    .accessibilityLabel(Text("Pitch bend"))
                caption("PITCH")
            }
            VStack(spacing: 6) {
                WheelView(value: state.modulation, bipolar: false,
                          onChange: { state.setModulation($0) },
                          onEnd: {})
                    .accessibilityLabel(Text("Modulation"))
                caption("MOD")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .background(WoodPanel())
    }

    private func caption(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 9, weight: .heavy))
            .tracking(1)
            .foregroundStyle(Color(hex: 0xE8D9C8).opacity(0.8))
    }
}

/// Dikey tekerlek: tırtıklı silindir görünümü
struct WheelView: View {
    var value: Float          // bipolar: -1...1, değilse 0...1
    var bipolar: Bool
    var onChange: (Float) -> Void
    var onEnd: () -> Void
    @State private var start: Float?

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color(hex: 0x050506))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.black, lineWidth: 2))
                    .shadow(color: .white.opacity(0.12), radius: 0, x: 0, y: 1)
                Canvas { ctx, size in
                    let norm = Double(bipolar ? value : value * 2 - 1)   // -1...1
                    let rect = CGRect(origin: .zero, size: size)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 6), with: .linearGradient(
                        Gradient(stops: [
                            .init(color: Color(hex: 0x070708), location: 0),
                            .init(color: Color(hex: 0x3E4046), location: 0.45),
                            .init(color: Color(hex: 0x4A4C52), location: 0.5),
                            .init(color: Color(hex: 0x070708), location: 1)]),
                        startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    // silindir üzerindeki tırtıklar
                    for k in -60...60 {
                        let theta = Double(k) * 0.075 + norm * 0.75
                        guard abs(theta) < .pi / 2 * 0.97 else { continue }
                        let y = size.height / 2 - CGFloat(sin(theta)) * size.height / 2
                        let shade = cos(theta)
                        ctx.fill(Path(CGRect(x: 3, y: y, width: size.width - 6, height: 1)),
                                 with: .color(.black.opacity(0.55 * shade)))
                        ctx.fill(Path(CGRect(x: 3, y: y + 1, width: size.width - 6, height: 0.6)),
                                 with: .color(.white.opacity(0.07 * shade)))
                    }
                    // konum işareti
                    let my = size.height / 2 - CGFloat(sin(norm * 0.75)) * size.height / 2
                    ctx.fill(Path(roundedRect: CGRect(x: 3, y: my - 2, width: size.width - 6, height: 4), cornerRadius: 1),
                             with: .color(.white.opacity(0.9)))
                }
                .padding(5)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if start == nil { start = value }
                        let range: Float = bipolar ? 2 : 1
                        let lo: Float = bipolar ? -1 : 0
                        let delta = Float(-g.translation.height / (h * 0.8)) * range
                        onChange(min(1, max(lo, (start ?? 0) + delta)))
                    }
                    .onEnded { _ in
                        start = nil
                        onEnd()
                    }
            )
        }
    }
}

struct KeyboardView: UIViewRepresentable {
    @EnvironmentObject var state: AppState

    func makeUIView(context: Context) -> KeyboardUIView {
        let view = KeyboardUIView()
        let state = self.state
        view.onNoteOn = { [weak state] note, velocity in
            state?.noteOn(note, velocity: velocity) ?? 0
        }
        view.onNoteOff = { [weak state] key in
            state?.noteOff(key)
        }
        return view
    }

    func updateUIView(_ view: KeyboardUIView, context: Context) {
        let s = state.settings
        view.configure(startNote: (s.octave + 1) * 12, keyWidth: CGFloat(s.keyWidth), rows: s.rows,
                       labels: s.labels, velocityMode: s.velocityMode)
        view.pressed = state.pressedNotes
    }
}
