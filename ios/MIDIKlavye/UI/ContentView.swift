import SwiftUI
import MIDICore

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var showSettings = false
    @State private var showRecordings = false

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ControlBar(showRecordings: $showRecordings, showSettings: $showSettings, compact: geo.size.height < 500)
                SoundpadArea()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(RadialGradient(colors: [Color(hex: 0x1A1C22), Color(hex: 0x050507)], center: .center,
                                       startRadius: 0, endRadius: 900).ignoresSafeArea())
            .overlay(alignment: .bottom) { SavedToast(showRecordings: $showRecordings) }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .sheet(isPresented: $showSettings) {
            SettingsSheet(midi: state.midi)
        }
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
