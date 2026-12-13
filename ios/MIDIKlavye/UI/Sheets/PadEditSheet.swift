import SwiftUI
import MIDICore

struct PadEditSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let index: Int
    @State private var pad: Pad
    @ObservedObject var library: SampleLibrary

    init(index: Int, pad: Pad, library: SampleLibrary) {
        self.index = index
        _pad = State(initialValue: pad)
        self.library = library
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sound") {
                    Picker("Source", selection: $pad.source) {
                        Section("Drums") {
                            ForEach(DrumID.allCases, id: \.self) { Text(Names.drum($0)).tag(PadSource.drum($0)) }
                        }
                        if !library.items.isEmpty {
                            Section("My Sounds") {
                                ForEach(library.items) { Text($0.name).tag(PadSource.sample($0.id)) }
                            }
                        }
                        Section("Instruments") {
                            ForEach(SynthPresetID.allCases, id: \.self) { Text(Names.synth($0)).tag(PadSource.synth($0)) }
                        }
                    }
                    if !pad.isDrum {
                        Picker("Note", selection: $pad.note) {
                            ForEach(21...108, id: \.self) { n in
                                Text(Theory.name(n, style: state.settings.labels == .solfege ? .solfege : .letter)).tag(n)
                            }
                        }
                    }
                    Picker("Behavior", selection: $pad.mode) {
                        Text("One shot").tag(PadMode.oneShot)
                        Text("Hold to play").tag(PadMode.hold)
                    }
                    .pickerStyle(.segmented)
                }
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 10) {
                        ForEach(0..<16, id: \.self) { i in
                            Circle()
                                .fill(Color(uiColor: Palette.pad(i)))
                                .frame(height: 30)
                                .overlay(Circle().stroke(Color.white, lineWidth: pad.color == i ? 3 : 0))
                                .onTapGesture { pad.color = i }
                                .accessibilityAddTraits(pad.color == i ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Button { state.previewPad(pad) } label: { Label("Test", systemImage: "play.fill") }
                }
            }
            .navigationTitle(Text("Pad \(PadBank.label(index))"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        state.settings.pads[index] = pad
                        dismiss()
                    }
                }
            }
            .onChange(of: pad.source) { source in
                switch source {
                case .drum(let d): pad.note = d.gmNote
                case .sample(let id): if let item = library.item(id) { pad.note = item.rootNote }
                case .synth: if pad.note < 21 || pad.note > 108 { pad.note = 60 }
                }
            }
        }
    }
}
