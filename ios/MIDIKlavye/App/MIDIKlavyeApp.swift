import SwiftUI

@main
struct MIDIKlavyeApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    guard url.pathExtension.lowercased() == "midikit" else { return }
                    Task { try? await state.importKit(from: url) }
                }
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true  // çalarken ekran kararmasın
                    #if DEBUG
                    Self.applyOrientationFlag()
                    #endif
                }
        }
    }

    #if DEBUG
    /// CI ekran görüntüleri için: `-uiLandscape YES` yatay yönü zorlar.
    private static func applyOrientationFlag() {
        guard UserDefaults.standard.bool(forKey: "uiLandscape") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            if #available(iOS 16.0, *) {
                scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
            }
        }
    }
    #endif
}
