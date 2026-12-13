import SwiftUI
import UniformTypeIdentifiers
import MIDICore

struct SoundsSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library: SampleLibrary
    @ObservedObject var recorder: Recorder
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Import your own sounds (WAV, MP3, M4A, AIFF, CAF…) or record with the microphone. A sound plays at its original pitch on its root note; other keys change its pitch automatically. Sounds are stored on this device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button { importing = true } label: { Label("Import File", systemImage: "square.and.arrow.down") }
                            .buttonStyle(.borderedProminent)
                        Spacer()
                        Button { toggleRecording() } label: {
                            if recorder.isRecording {
                                Label(String(format: "%.1f s", recorder.elapsed), systemImage: "stop.circle.fill")
                            } else {
                                Label("Record", systemImage: "mic.circle")
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(recorder.isRecording ? .red : .accentColor)
                    }
                    if let message {
                        Text(message).font(.footnote)
                    }
                }

                Section("My Sounds") {
                    if library.items.isEmpty {
                        Text("No sounds yet. Import a file or make a recording.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(library.items) { item in
                        SoundRow(item: item, failed: library.failed.contains(item.id)) {
                            dismiss()
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { state.deleteSound(library.items[i].id) }
                    }
                }

                Section {
                    Text("Storage used: \(ByteCountFormatter.string(fromByteCount: library.storageBytes, countStyle: .file))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("My Sounds")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): Task { await importAll(urls) }
                case .failure(let error): message = error.localizedDescription
                }
            }
        }
    }

    private func importAll(_ urls: [URL]) async {
        var added = 0
        var failedNames: [String] = []
        for url in urls {
            message = String(localized: "Loading \(url.lastPathComponent)…")
            do {
                try await library.importFile(url)
                added += 1
            } catch {
                failedNames.append(url.lastPathComponent)
            }
        }
        var parts: [String] = []
        if added > 0 { parts.append(String(localized: "\(added) sound(s) added.")) }
        if !failedNames.isEmpty { parts.append(String(localized: "Could not read: \(failedNames.joined(separator: ", "))")) }
        message = parts.joined(separator: " ")
    }

    private func toggleRecording() {
        if recorder.isRecording {
            guard let url = recorder.stop(audio: state.audio) else { return }
            Task {
                do {
                    try await library.addRecording(at: url)
                    message = String(localized: "Recording added. You can set its root note to match its pitch.")
                } catch {
                    message = String(localized: "The recording could not be read.")
                }
            }
        } else {
            Task {
                let ok = await recorder.start(audio: state.audio)
                if !ok { message = String(localized: "Microphone access was denied. You can allow it in Settings.") }
            }
        }
    }
}

struct SoundRow: View {
    @EnvironmentObject var state: AppState
    @State var item: SoundItem
    var failed: Bool
    var onPlayOnKeyboard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Name", text: $item.name)
                    .font(.headline)
                    .submitLabel(.done)
                Button { state.preview(sound: item.id) } label: { Image(systemName: "play.fill") }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(Text("Listen"))
            }
            HStack {
                Picker("Root note", selection: $item.rootNote) {
                    ForEach(0...127, id: \.self) { Text(Theory.name($0)).tag($0) }
                }
                .pickerStyle(.menu)
                Spacer()
                Toggle("Loop", isOn: $item.loop).fixedSize()
            }
            HStack {
                Button("Play on keyboard") {
                    state.settings.instrument = .sample(item.id)
                    state.settings.mode = .keys
                    onPlayOnKeyboard()
                }
                .buttonStyle(.bordered)
                Spacer()
                Text(String(format: "%.1f s", item.duration))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if failed {
                Text("This device could not decode this file.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .onChange(of: item) { updated in
            var copy = updated
            if copy.name.trimmingCharacters(in: .whitespaces).isEmpty { copy.name = String(localized: "Sound") }
            state.library.update(copy)
        }
    }
}
