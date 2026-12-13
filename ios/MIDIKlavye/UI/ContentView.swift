import SwiftUI
import MIDICore

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var showSounds = false
    @State private var showSettings = false
    @State private var showRecordings = false

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 500
            VStack(spacing: 0) {
                TransportBar(showRecordings: $showRecordings, showSettings: $showSettings, compact: compact)
                if state.settings.mode != .soundpad {
                    TopPanel(showSounds: $showSounds, showSettings: $showSettings, compact: true)
                    Rectangle().fill(Color.black).frame(height: 2)
                }
                Group {
                    switch state.settings.mode {
                    case .soundpad: SoundpadArea()
                    case .keys: KeysArea()
                    case .pads: PadsArea()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(background.ignoresSafeArea())
            .overlay(alignment: .bottom) { SavedToast(showRecordings: $showRecordings) }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .sheet(isPresented: $showSounds) {
            SoundsSheet(library: state.library, recorder: state.recorder)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(midi: state.midi)
        }
        .sheet(isPresented: $showRecordings) {
            RecordingsSheet(store: state.recordings)
        }
    }

    @ViewBuilder private var background: some View {
        if state.settings.mode == .soundpad {
            RadialGradient(colors: [Color(hex: 0x1A1C22), Color(hex: 0x050507)], center: .center, startRadius: 0, endRadius: 900)
        } else {
            BrushedMetal()
        }
    }
}

/// Kayıt bitince kısa bilgi
private struct SavedToast: View {
    @EnvironmentObject var state: AppState
    @Binding var showRecordings: Bool

    var body: some View {
        if state.lastSavedRecording != nil {
            Button {
                state.lastSavedRecording = nil
                showRecordings = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(PadColors.column(3)))
                    Text("Recording saved")
                    Text("Open").foregroundStyle(Color(PadColors.ring))
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(Color(hex: 0x1C1E23)).shadow(radius: 10))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                withAnimation { state.lastSavedRecording = nil }
            }
        }
    }
}

/// Basit tekrarlanabilir rastgele sayı (dokular her çizimde aynı görünsün)
struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(state >> 33) / CGFloat(UInt32.max >> 1)
    }
}

/// Koyu fırçalanmış alüminyum gövde
struct BrushedMetal: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x34363C), Color(hex: 0x1D1E22)], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                var rng = SeededRandom(seed: 7)
                let count = Int(size.height * 1.6)
                for _ in 0..<count {
                    let y = rng.next() * size.height
                    let x = rng.next() * size.width * 0.3
                    let w = size.width * (0.4 + rng.next() * 0.8)
                    let a = 0.015 + rng.next() * 0.035
                    ctx.fill(Path(CGRect(x: x, y: y, width: w, height: 0.6)), with: .color(.white.opacity(a)))
                }
            }
        }
        .drawingGroup()
    }
}

/// Lake kaplı ceviz ahşap yan panel
struct WoodPanel: View {
    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x4A2412), Color(hex: 0x7B4524), Color(hex: 0x6A3A1E), Color(hex: 0x4A2412)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            var rng = SeededRandom(seed: 3)
            let lines = max(6, Int(size.width / 2.2))
            for i in 0..<lines {
                let x0 = CGFloat(i) * size.width / CGFloat(lines) + rng.next() * 2
                let amp = 1 + rng.next() * 3
                let freq = 2 + rng.next() * 4
                let phase = rng.next() * 6
                var p = Path()
                p.move(to: CGPoint(x: x0, y: 0))
                var y: CGFloat = 0
                while y <= size.height {
                    let x = x0 + sin(y / size.height * freq + phase) * amp
                    p.addLine(to: CGPoint(x: x, y: y))
                    y += 6
                }
                ctx.stroke(p, with: .color(Color.black.opacity(0.06 + rng.next() * 0.14)), lineWidth: 0.5 + rng.next() * 1.2)
            }
            // lake parlaması
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.0), Color.white.opacity(0.10), Color.white.opacity(0.0)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
        }
        .drawingGroup()
    }
}
