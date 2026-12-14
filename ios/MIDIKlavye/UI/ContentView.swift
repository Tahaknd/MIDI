import SwiftUI
import MIDICore

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var showSettings = false
    @State private var showRecordings = false
    @State private var showMixer = false

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                let stacked = geo.size.width < 1100 && geo.size.height > geo.size.width
                ControlBar(showRecordings: $showRecordings, showSettings: $showSettings, compact: geo.size.height < 500,
                           stacked: stacked)
                SoundpadArea()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                PerformanceStrip(showMixer: $showMixer, compact: geo.size.height < 500, stacked: stacked)
            }
            .background(RadialGradient(colors: [Color(hex: 0x1A1C22), Color(hex: 0x050507)], center: .center,
                                       startRadius: 0, endRadius: 900).ignoresSafeArea())
            .overlay(alignment: .bottom) { SavedToast(showRecordings: $showRecordings).padding(.bottom, 70) }
            .overlay { if state.showOnboarding { OnboardingView() } }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onChange(of: state.demoOpen) { v in
            if v == "mixer" { showMixer = true }
            if v == "recordings" { showRecordings = true }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(midi: state.midi)
        }
        .sheet(isPresented: $showMixer) { MixerSheet().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showRecordings) {
            RecordingsSheet(store: state.recordings)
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
                    Text("Open · Make video").foregroundStyle(Color(PadColors.ring))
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

/// İlk açılışta 3 adımlık kısa tanıtım
private struct OnboardingView: View {
    @EnvironmentObject var state: AppState
    @State private var page = 0

    private struct Card { let icon: String; let color: UIColor; let title: LocalizedStringKey; let text: LocalizedStringKey }
    private let cards: [Card] = [
        Card(icon: "square.grid.3x3.fill", color: PadColors.column(3), title: "Tap a pad",
             text: "Pads in the first 6 columns start loops in time. Tap again to stop. The last 2 columns, Hits and FX, play once per tap."),
        Card(icon: "repeat.circle.fill", color: UIColor.systemPink, title: "Make your own loop",
             text: "Tap Record Loop and play pads: what you play repeats. Tap again to add another layer."),
        Card(icon: "slider.horizontal.3", color: PadColors.column(7), title: "Your sounds on any pad",
             text: "Tap Edit Pads, then a pad: import a file or record with the mic. Press REC to save your performance."),
    ]

    var body: some View {
        let c = cards[page]
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: c.icon).font(.system(size: 54, weight: .bold)).foregroundStyle(Color(c.color))
                    .shadow(color: Color(c.color).opacity(0.7), radius: 16)
                Text(c.title).font(.system(size: 26, weight: .heavy, design: .rounded))
                Text(c.text).font(.system(size: 17)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ForEach(0..<cards.count, id: \.self) { i in
                        Circle().fill(Color.white.opacity(i == page ? 1 : 0.3)).frame(width: 8, height: 8)
                    }
                }
                HStack {
                    Button("Skip") { finish() }.foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Button {
                        if page < cards.count - 1 { withAnimation { page += 1 } } else { finish() }
                    } label: {
                        Text(page < cards.count - 1 ? "Next" : "Start Playing")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22).padding(.vertical, 12)
                            .background(Capsule().fill(Color(c.color)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(.white)
            .padding(28)
            .frame(maxWidth: 440)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: 0x16181D)))
            .padding(24)
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "onboarded.v1")
        withAnimation { state.showOnboarding = false }
    }
}
