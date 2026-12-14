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
                Section {
                    NavigationLink { SoundsSheetContent() } label: { Label("My Sounds", systemImage: "waveform") }
                    Button(role: .destructive) { state.resetKitOverrides() } label: {
                        Label("Reset all pads in this kit", systemImage: "arrow.uturn.backward")
                    }
                }

                if !state.userKits.isEmpty {
                    Section("Saved Kits") {
                        ForEach(state.userKits) { k in
                            KitRow(kit: k)
                        }
                    }
                }

                Section("Pads") {
                    Picker("Pad style", selection: $state.settings.padStyle) {
                        ForEach(PadStyle.allCases, id: \.self) { Text(Names.padStyle($0)).tag($0) }
                    }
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
                    Text("Other apps (GarageBand, AUM, DAWs) see this app as the MIDI source “Glowpad”. USB and network MIDI devices appear automatically.")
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

/// Kayıtlı kit: yeniden adlandır / sil
private struct KitRow: View {
    @EnvironmentObject var state: AppState
    let kit: UserKit
    @State private var renaming = false
    @State private var name = ""
    @State private var confirmDelete = false

    var body: some View {
        HStack {
            Image(systemName: "star.fill").foregroundStyle(.yellow)
            Text(kit.name)
            Spacer()
            Text("\(Int(kit.tempo)) BPM").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Menu {
                Button { name = kit.name; renaming = true } label: { Label("Rename", systemImage: "pencil") }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
            } label: { Image(systemName: "ellipsis.circle") }
        }
        .alert("Rename", isPresented: $renaming) {
            TextField("Kit name", text: $name)
            Button("Save") { state.renameKit(kit.id, to: name) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this kit?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { state.deleteKit(kit.id) }
        } message: {
            Text("Your sounds stay in My Sounds.")
        }
    }
}

/// Ayarlar içinden ses kütüphanesi
private struct SoundsSheetContent: View {
    @EnvironmentObject var state: AppState
    var body: some View { SoundsSheet(library: state.library, recorder: state.recorder) }
}

/// Apple'ın Bluetooth MIDI cihaz eşleştirme ekranı
struct BluetoothMIDIView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> CABTMIDICentralViewController {
        CABTMIDICentralViewController()
    }

    func updateUIViewController(_ controller: CABTMIDICentralViewController, context: Context) {}
}
