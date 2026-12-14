import SwiftUI
import UniformTypeIdentifiers
import MIDICore

/// Bir padin sesini seç: kitin sesi, kendi sesin (dosya / mikrofon), davul ya da boş
struct PadSetupSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let column: Int
    let row: Int
    @ObservedObject var library: SampleLibrary
    @ObservedObject var recorder: Recorder
    @State private var importing = false
    @State private var message: String?

    private var current: PadOverride? { state.override(column: column, row: row) }
    private var kitPadEmpty: Bool {
        if case .empty = state.kit.pad(column: column, row: row).action { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(PadColors.column(current?.color ?? column)))
                            .frame(width: 56, height: 56)
                            .shadow(color: Color(PadColors.column(current?.color ?? column)).opacity(0.7), radius: 8)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(summary).font(.headline).lineLimit(2)
                            Text("\(Names.column(KitColumn(rawValue: column)!)) · \(String(localized: "Row")) \(row + 1)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { state.previewPad(column: column, row: row) } label: {
                            Label("Listen", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(state.face(column: column, row: row).empty)
                    }
                    .padding(.vertical, 4)
                }

                Section("Sound") {
                    if !kitPadEmpty {
                        choiceRow(title: String(localized: "Original kit sound"), icon: "sparkles", selected: current == nil) {
                            state.setOverride(nil, column: column, row: row)
                        }
                    }
                    choiceRow(title: String(localized: "Empty (no sound)"), icon: "square.dashed",
                              selected: current?.source == .empty) {
                        set(.empty)
                    }
                }

                Section {
                    HStack {
                        Button { importing = true } label: { Label("Import File", systemImage: "square.and.arrow.down") }
                            .buttonStyle(.borderedProminent)
                        Spacer()
                        Button { toggleMic() } label: {
                            if recorder.isRecording {
                                Label(String(format: "%.1f s", recorder.elapsed), systemImage: "stop.circle.fill")
                            } else {
                                Label("Record with Mic", systemImage: "mic.fill")
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(recorder.isRecording ? .red : .accentColor)
                    }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    ForEach(library.items.reversed()) { item in
                        HStack {
                            choiceRow(title: item.name, icon: "waveform", selected: current?.source == .sample(item.id),
                                      detail: String(format: "%.1f s", item.duration)) {
                                set(.sample(item.id))
                            }
                            Button { state.preview(sound: item.id) } label: { Image(systemName: "play.circle") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(Text("Listen"))
                        }
                    }
                } header: {
                    Text("My Sounds")
                } footer: {
                    Text("WAV, MP3, M4A, AIFF… from Files, or record with the microphone. Your sounds stay on this device.")
                }

                if case .sample(let sid) = current?.source, let o = current {
                    Section {
                        if let data = library.playback(sid)?.data {
                            WaveformView(data: data, start: o.start, end: o.end, reverse: o.reverse,
                                         color: Color(PadColors.column(o.color ?? column)))
                                .frame(height: 70)
                                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                        }
                        LabeledSlider(title: "Start", value: Binding(get: { o.start }, set: { v in edit { $0.start = min(v, $0.end - 0.02) } }),
                                      text: percent(o.start))
                        LabeledSlider(title: "End", value: Binding(get: { o.end }, set: { v in edit { $0.end = max(v, $0.start + 0.02) } }),
                                      text: percent(o.end))
                        LabeledSlider(title: "Volume", value: Binding(get: { Double(o.gain) }, set: { v in edit { $0.gain = Float(v) } }),
                                      text: percent(Double(o.gain)))
                        Stepper(value: Binding(get: { o.pitch }, set: { v in edit { $0.pitch = v } }), in: -12...12) {
                            HStack {
                                Text("Pitch")
                                Spacer()
                                Text(o.pitch == 0 ? "0" : String(format: "%+d", o.pitch)).monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                        Toggle("Reverse", isOn: Binding(get: { o.reverse }, set: { v in edit { $0.reverse = v } }))
                    } header: {
                        Text("Edit Sound")
                    } footer: {
                        Text("Cut the silence at the start with Start. Pitch is in semitones.")
                    }

                    Section {
                        Picker("Play mode", selection: Binding(get: { current?.mode ?? .oneShot }, set: { setMode($0) })) {
                            Text("One shot").tag(PadOverride.PlayMode.oneShot)
                            Text("Hold").tag(PadOverride.PlayMode.hold)
                            Text("Loop").tag(PadOverride.PlayMode.loop)
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("Play mode")
                    } footer: {
                        Text("One shot: plays to the end on each tap. Hold: plays while your finger is down. Loop: starts on the next bar and repeats in time with the tempo until you tap again.")
                    }
                }

                Section("Drum Sounds") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(DrumID.allCases, id: \.self) { d in
                            let on = current?.source == .drum(d)
                            Button { set(.drum(d)) } label: {
                                Text(Names.drum(d))
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color(PadColors.column(column)) : Color.secondary.opacity(0.15)))
                                    .foregroundStyle(on ? Color.black : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if current != nil, current?.source != .empty {
                    Section("Color") {
                        HStack(spacing: 10) {
                            ForEach(0..<8, id: \.self) { i in
                                let on = (current?.color ?? column) == i
                                Circle().fill(Color(PadColors.column(i)))
                                    .frame(width: 30, height: 30)
                                    .overlay(Circle().strokeBorder(Color.white, lineWidth: on ? 3 : 0))
                                    .onTapGesture { setColor(i) }
                                    .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if current != nil {
                    Section {
                        Button(role: .destructive) { state.setOverride(nil, column: column, row: row) } label: {
                            Label("Reset this pad", systemImage: "arrow.uturn.backward")
                        }
                    }
                }
            }
            .navigationTitle("Pad Sound")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    Task {
                        message = String(localized: "Loading \(url.lastPathComponent)…")
                        do {
                            let item = try await library.importFile(url)
                            set(.sample(item.id))
                            message = nil
                        } catch {
                            message = String(localized: "This audio file could not be read.")
                        }
                    }
                case .failure(let error):
                    message = error.localizedDescription
                }
            }
        }
        .onDisappear { if recorder.isRecording { _ = recorder.stop(audio: state.audio) } }
    }

    private var summary: String {
        let f = state.face(column: column, row: row)
        if f.empty { return String(localized: "Empty (no sound)") }
        if current == nil { return f.label.isEmpty ? String(localized: "Original kit sound") : f.label }
        return f.label
    }

    private func choiceRow(title: String, icon: String, selected: Bool, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).frame(width: 24).foregroundStyle(Color(PadColors.column(column)))
                Text(title).foregroundStyle(Color.primary).lineLimit(1)
                Spacer()
                if let detail { Text(detail).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).fontWeight(.bold) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func set(_ source: PadOverride.Source) {
        var o = current ?? PadOverride(source: source)
        o.source = source
        if case .sample(let id) = source, current?.source != source {
            // uzun sesler varsayılan olarak loop, kısa sesler tek vuruş
            let dur = library.item(id)?.duration ?? 0
            o.mode = dur >= 1.5 ? .loop : .oneShot
        }
        state.setOverride(o, column: column, row: row)
    }

    private func edit(_ change: (inout PadOverride) -> Void) {
        guard var o = current else { return }
        change(&o)
        state.setOverride(o, column: column, row: row)
    }

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    private func setMode(_ m: PadOverride.PlayMode) {
        guard var o = current else { return }
        o.mode = m
        state.setOverride(o, column: column, row: row)
    }

    private func setColor(_ i: Int) {
        guard var o = current else { return }
        o.color = i
        state.setOverride(o, column: column, row: row)
    }

    private func toggleMic() {
        if recorder.isRecording {
            guard let url = recorder.stop(audio: state.audio) else { return }
            Task {
                do {
                    let item = try await library.addRecording(at: url)
                    set(.sample(item.id))
                    message = nil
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

private struct LabeledSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let text: String

    var body: some View {
        HStack {
            Text(title).frame(width: 70, alignment: .leading)
            Slider(value: $value, in: 0...1).accessibilityLabel(Text(title))
            Text(text).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
        }
    }
}

/// Ses dalga şekli; kırpılan kısımlar soluk
struct WaveformView: View {
    let data: SampleData
    let start: Double
    let end: Double
    let reverse: Bool
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let bars = max(1, Int(size.width / 3))
            let per = max(1, data.frames / bars)
            for b in 0..<bars {
                let src = reverse ? bars - 1 - b : b
                var peak: Float = 0
                let from = src * per
                var i = from
                let stride = max(1, per / 64)
                while i < min(data.frames, from + per) { peak = max(peak, abs(data[i])); i += stride }
                let h = max(1, CGFloat(min(1, peak)) * size.height)
                let x = CGFloat(b) * 3
                let frac = Double(b) / Double(bars)
                let inside = frac >= start && frac <= end
                ctx.fill(Path(roundedRect: CGRect(x: x, y: (size.height - h) / 2, width: 2, height: h), cornerRadius: 1),
                         with: .color(inside ? color : Color.secondary.opacity(0.3)))
            }
        }
        .accessibilityHidden(true)
    }
}
