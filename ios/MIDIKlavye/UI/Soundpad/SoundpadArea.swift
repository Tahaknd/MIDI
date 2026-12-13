import SwiftUI
import MIDICore

/// Launchpad tarzı ana ekran: 8×8 ışıklı pad, üstte sütun butonları, sağda sahne butonları, solda transport.
struct SoundpadArea: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        GeometryReader { geo in
            let pitch = cellPitch(geo.size)
            let btn = pitch * 0.56
            let grid = pitch * 8 - pitch * 0.12
            HStack(alignment: .bottom, spacing: pitch * 0.22) {
                // sol: transport
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { i in
                        leftButton(i, size: btn).frame(width: pitch, height: pitch)
                    }
                }
                VStack(spacing: pitch * 0.18) {
                    // üst: sütun butonları
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { c in
                            columnButton(c, size: btn).frame(width: pitch, height: btn)
                        }
                    }
                    .frame(width: grid + pitch * 0.12)
                    SoundpadGrid()
                        .frame(width: grid, height: grid)
                }
                // sağ: sahne
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { r in
                        sceneButton(r, size: btn).frame(width: pitch, height: pitch)
                    }
                }
            }
            .padding(.horizontal, pitch * 0.3)
            .padding(.vertical, pitch * 0.28)
            .background(Chassis(radius: pitch * 0.45))
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(8)
    }

    /// Bir pad + boşluk; ızgara 8 hücre + 2 yan sütun + üst buton sırası sığacak şekilde
    private func cellPitch(_ s: CGSize) -> CGFloat {
        let byWidth = (s.width - 16) / 10.9
        let byHeight = (s.height - 16) / 9.55
        return max(24, min(byWidth, byHeight))
    }

    // MARK: Butonlar

    @ViewBuilder
    private func leftButton(_ i: Int, size: CGFloat) -> some View {
        switch i {
        case 0:
            RoundGlowButton(icon: state.transportRunning || state.anyLoopLaunched ? "stop.fill" : "play.fill",
                            color: PadColors.ring, lit: state.transportRunning, size: size) {
                if state.anyLoopLaunched { state.stopAllLoops() } else { state.launchScene(0) }
            }
            .accessibilityLabel(Text(state.anyLoopLaunched ? "Stop" : "Play"))
        case 1:
            RecordButton(size: size)
        case 2:
            RoundGlowButton(icon: "metronome.fill", color: PadColors.ring, lit: state.settings.metronome, size: size) {
                state.settings.metronome.toggle()
            }
            .accessibilityLabel(Text("Metronome"))
        case 3:
            RoundGlowButton(text: "TAP", color: PadColors.ring, lit: false, size: size) { state.tapTempo() }
                .accessibilityLabel(Text("Tap tempo"))
        case 4:
            RoundGlowButton(icon: "plus", color: PadColors.ring, lit: false, size: size) { state.nudgeTempo(1) }
                .accessibilityLabel(Text("Tempo up"))
        case 5:
            RoundGlowButton(icon: "minus", color: PadColors.ring, lit: false, size: size) { state.nudgeTempo(-1) }
                .accessibilityLabel(Text("Tempo down"))
        case 6:
            RoundGlowButton(icon: "chevron.up", color: UIColor(hex: 0xFF9A4A), lit: false, size: size) { stepKit(-1) }
                .accessibilityLabel(Text("Previous kit"))
        default:
            RoundGlowButton(icon: "chevron.down", color: UIColor(hex: 0xFF9A4A), lit: false, size: size) { stepKit(1) }
                .accessibilityLabel(Text("Next kit"))
        }
    }

    private func stepKit(_ d: Int) {
        let all = SoundKits.all
        let i = all.firstIndex { $0.id == state.kit.id } ?? 0
        state.selectKit(all[(i + d + all.count) % all.count].id)
    }

    private func columnButton(_ c: Int, size: CGFloat) -> some View {
        let col = KitColumn(rawValue: c)!
        let playing = col.track.map { state.launchedRow[$0] != nil } ?? false
        return RoundGlowButton(icon: Names.columnIcon(col), color: PadColors.column(c), lit: playing, size: size, dimIdle: col.track == nil) {
            state.stopColumn(c)
        }
        .accessibilityLabel(Text(Names.column(col)))
        .accessibilityHint(Text("Stops this column"))
    }

    private func sceneButton(_ r: Int, size: CGFloat) -> some View {
        let lit = (0..<6).allSatisfy { state.launchedRow[$0] == r }
        return RoundGlowButton(icon: "play.fill", color: PadColors.ring, lit: lit, size: size) { state.launchScene(r) }
            .accessibilityLabel(Text("Launch row \(r + 1)"))
    }
}

struct SoundpadGrid: UIViewRepresentable {
    @EnvironmentObject var state: AppState

    func makeUIView(context: Context) -> SoundpadGridUIView {
        let v = SoundpadGridUIView()
        let state = self.state
        v.sequencer = state.sequencer
        v.onTap = { [weak state] c, r, vel in state?.tapSoundpad(column: c, row: r, velocity: vel) }
        return v
    }

    func updateUIView(_ v: SoundpadGridUIView, context: Context) {
        v.configure(kit: state.kit, launched: state.launchedRow, sounding: state.soundingRow)
    }
}

/// Mat siyah gövde, ince eğimli kenar
struct Chassis: View {
    var radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(hex: 0x17181C), Color(hex: 0x0B0C0E)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            .shadow(color: .black.opacity(0.8), radius: 18, y: 10)
    }
}

/// Yuvarlak, arkadan aydınlatmalı buton
struct RoundGlowButton: View {
    var icon: String? = nil
    var text: String? = nil
    var color: UIColor
    var lit: Bool
    var size: CGFloat
    var dimIdle = false
    var action: () -> Void

    @State private var pressed = false

    var body: some View {
        let c = Color(color)
        let on = lit || pressed
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: on ? [Color(color.mixed(with: .white, amount: 0.55)), c]
                                                    : [c.opacity(dimIdle ? 0.22 : 0.42), c.opacity(dimIdle ? 0.10 : 0.2)],
                                         center: .init(x: 0.5, y: 0.4), startRadius: 0, endRadius: size * 0.6))
                    .overlay(Circle().strokeBorder(Color.white.opacity(on ? 0.35 : 0.08), lineWidth: 1))
                    .shadow(color: on ? c.opacity(0.9) : .clear, radius: size * 0.35)
                Group {
                    if let icon { Image(systemName: icon).font(.system(size: size * 0.36, weight: .heavy)) }
                    if let text { Text(text).font(.system(size: size * 0.26, weight: .black, design: .rounded)) }
                }
                .foregroundStyle(on ? Color.black.opacity(0.7) : Color.white.opacity(dimIdle ? 0.35 : 0.8))
            }
            .frame(width: size, height: size)
            .scaleEffect(pressed ? 0.92 : 1)
        }
        .buttonStyle(PressTracking(pressed: $pressed))
    }
}

struct PressTracking: ButtonStyle {
    @Binding var pressed: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { pressed = $0 }
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// Kayıt butonu: kayıttayken kırmızı yanıp söner
struct RecordButton: View {
    @EnvironmentObject var state: AppState
    var size: CGFloat
    @State private var blink = false

    var body: some View {
        RoundGlowButton(icon: "record.circle", color: UIColor(hex: 0xFF3B4E), lit: state.isRecording && blink, size: size) {
            state.toggleRecording()
        }
        .accessibilityLabel(Text(state.isRecording ? "Stop recording" : "Record"))
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            blink = state.isRecording ? !blink : false
        }
    }
}
