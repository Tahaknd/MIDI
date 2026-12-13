import SwiftUI

@main
struct MIDIKlavyeApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .preferredColorScheme(.dark)
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }  // çalarken ekran kararmasın
        }
    }
}
