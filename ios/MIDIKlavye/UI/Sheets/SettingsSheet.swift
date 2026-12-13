import SwiftUI
import CoreAudioKit
import MIDICore

struct SettingsSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var midi: MIDIManager

    var body: some View {
        NavigationStack {
            Form {
                Section("Keyboard") {
                    Picker("Note names", selection: $state.settings.labels) {
                        ForEach(NoteLabelStyle.allCases, id: \.self) { Text(Names.labelStyle($0)).tag($0) }
                    }
                    VStack(alignment: .leading) {
                        Text("Key width: \(Int(state.settings.keyWidth)) pt")
                        Slider(value: $state.settings.keyWidth, in: 32...110, step: 1)
                    }
                    Picker("Rows", selection: $state.settings.rows) {
                        Text("Single row").tag(1)
                        Text("Two rows").tag(2)
                    }
                    Toggle("Pitch & mod wheels", isOn: $state.settings.showWheels)
                    Picker("Pitch bend range", selection: $state.settings.bendRange) {
                        ForEach([1, 2, 3, 5, 7, 12], id: \.self) { Text("± \($0) semitones").tag($0) }
                    }
                    Picker("Velocity", selection: $state.settings.velocityMode) {
                        ForEach(VelocityMode.allCases, id: \.self) { Text(Names.velocityMode($0)).tag($0) }
                    }
                }

                Section("Pads") {
                    Toggle("Haptic feedback", isOn: $state.settings.haptics)
                    Toggle("Send drums on MIDI channel 10", isOn: $state.settings.drumsOnChannel10)
                }

                Section {
                    Toggle("Send MIDI", isOn: $state.settings.midiOut)
                    if state.settings.midiOut {
                        Picker("Destination", selection: $state.settings.midiDestination) {
                            Text("All devices").tag("all")
                            ForEach(midi.destinations) { Text($0.name).tag($0.id) }
                        }
                        Picker("MIDI channel", selection: $state.settings.midiChannel) {
                            ForEach(1...16, id: \.self) { Text("\($0)").tag($0) }
                        }
                        Toggle("Also play sound on this device", isOn: $state.settings.localSound)
                    }
                    Toggle("Listen to MIDI input", isOn: $state.settings.midiIn)
                    NavigationLink {
                        BluetoothMIDIView()
                            .navigationTitle("Bluetooth MIDI")
                            .ignoresSafeArea(edges: .bottom)
                    } label: {
                        Label("Bluetooth MIDI devices", systemImage: "dot.radiowaves.left.and.right")
                    }
                    if !midi.sourceNames.isEmpty {
                        LabeledContent("Connected inputs", value: midi.sourceNames.joined(separator: ", "))
                    }
                } header: {
                    Text("MIDI")
                } footer: {
                    Text("Other apps (GarageBand, AUM, DAWs) see this app as the MIDI source “MIDI Klavye”. USB and network MIDI devices appear automatically.")
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Label("Change app language", systemImage: "globe")
                    }
                } header: {
                    Text("Language")
                } footer: {
                    Text("The app follows your device language. You can pick a different language for this app only in the Settings app.")
                }

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// Apple'ın Bluetooth MIDI cihaz eşleştirme ekranı
struct BluetoothMIDIView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> CABTMIDICentralViewController {
        CABTMIDICentralViewController()
    }

    func updateUIViewController(_ controller: CABTMIDICentralViewController, context: Context) {}
}
