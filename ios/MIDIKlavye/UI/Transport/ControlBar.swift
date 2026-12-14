import SwiftUI
import MIDICore

/// Üst kontrol paneli: her kontrol etiketli ve büyük
struct ControlBar: View {
    @EnvironmentObject var state: AppState
    @Binding var showRecordings: Bool
    @Binding var showSettings: Bool
    var compact: Bool
    /// Dikey telefon/tablet: kontroller satırlara dizilir, hepsi görünür
    var stacked = false
    @State private var naming = false
    @State private var newName = ""
    @State private var shareURL: URL?
    @State private var importing = false
    @State private var errorText: String?
    @State private var showHelp = false

    var body: some View {
        Group {
            if stacked { stackedBody } else { rowBody }
        }
        .background(Color(hex: 0x0A0B0D))
        .onChange(of: state.demoOpen) { v in if v == "help" { showHelp = true } }
        .modifier(BarSheets(state: state, naming: $naming, newName: $newName, errorText: $errorText,
                            shareURL: $shareURL, importing: $importing, showHelp: $showHelp))
    }

    private var stackedBody: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                LogoMark(size: 34)
                kitMenu.frame(maxWidth: .infinity)
                playButton
            }
            HStack(spacing: 8) {
                tempoBox.fixedSize().layoutPriority(1)
                toggle(icon: "metronome.fill", title: "Metronome", on: state.settings.metronome, wide: true) { state.settings.metronome.toggle() }
                    .layoutPriority(0)
                recordButton.fixedSize().layoutPriority(2)
            }
            HStack(spacing: 8) {
                toggle(icon: "tray.full.fill", title: "Recordings", on: false, wide: true) { showRecordings = true }
                toggle(icon: state.editingPads ? "checkmark" : "slider.horizontal.3",
                       title: state.editingPads ? "Done" : "Edit Pads", on: state.editingPads,
                       tint: PadColors.column(7), wide: true) { state.editingPads.toggle() }
                toggle(icon: "gearshape.fill", title: "Settings", on: false, wide: true) { showSettings = true }
                toggle(icon: "questionmark.circle.fill", title: "Help", on: false, tint: PadColors.column(7), wide: true) { showHelp = true }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var rowBody: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compact ? 8 : 12) {
                LogoMark(size: compact ? 30 : 38)
                kitMenu
                playButton
                tempoBox
                toggle(icon: "metronome.fill", title: "Metronome", on: state.settings.metronome) { state.settings.metronome.toggle() }
                recordButton
                toggle(icon: "tray.full.fill", title: "Recordings", on: false) { showRecordings = true }
                toggle(icon: state.editingPads ? "checkmark" : "slider.horizontal.3",
                       title: state.editingPads ? "Done" : "Edit Pads", on: state.editingPads,
                       tint: PadColors.column(7)) { state.editingPads.toggle() }
                toggle(icon: "gearshape.fill", title: "Settings", on: false) { showSettings = true }
                toggle(icon: "questionmark.circle.fill", title: "Help", on: false, tint: PadColors.column(7)) { showHelp = true }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 6 : 10)
            .frame(minWidth: 0)
        }
    }

    // MARK: Parçalar

    private var height: CGFloat { compact ? 44 : 54 }

    private func caption(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.system(size: compact ? 9 : 10, weight: .heavy)).textCase(.uppercase).opacity(0.6).lineLimit(1)
    }

    private var kitMenu: some View {
        Menu {
            Picker("Style", selection: Binding(get: { state.kit.id }, set: { state.selectKit($0) })) {
                ForEach(SoundKits.all) { k in
                    if k.id == SoundKits.customID {
                        Label("My Kit (empty, fill with your sounds)", systemImage: "square.dashed").tag(k.id)
                    } else {
                        Text("\(k.name) · \(Int(k.bpm)) BPM").tag(k.id)
                    }
                }
            }
            if !state.userKits.isEmpty {
                Section("Saved Kits") {
                    Picker("Saved Kits", selection: Binding(get: { state.kit.id }, set: { state.selectKit($0) })) {
                        ForEach(state.userKits) { k in Label(k.name, systemImage: "star.fill").tag(k.id) }
                    }
                }
            }
            Section {
                Button { newName = ""; naming = true } label: { Label("Save Kit As…", systemImage: "square.and.arrow.down.on.square") }
                Button {
                    do { shareURL = try state.exportKit() } catch { errorText = String(localized: "The kit could not be exported.") }
                } label: { Label("Share Kit…", systemImage: "square.and.arrow.up") }
                Button { importing = true } label: { Label("Open Kit File…", systemImage: "folder") }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                caption("Style")
                HStack(spacing: 6) {
                    Text(state.kitDisplayName).font(.system(size: compact ? 15 : 17, weight: .heavy, design: .rounded))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).opacity(0.7)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minWidth: compact ? 110 : 140, minHeight: height, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
        }
        .accessibilityLabel(Text("Style"))
    }

    private var playButton: some View {
        let on = state.anyLoopLaunched || state.looperState != .idle
        let color = on ? Color(hex: 0xFF5470) : Color(PadColors.column(3))
        return Button { state.playStop() } label: {
            HStack(spacing: 8) {
                Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: compact ? 16 : 20, weight: .black))
                Text(on ? "Stop" : "Play").font(.system(size: compact ? 14 : 16, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 18)
            .frame(minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(on ? "Stop" : "Play"))
    }

    private var tempoBox: some View {
        HStack(spacing: 4) {
            stepButton("minus") { state.nudgeTempo(-1) }.accessibilityLabel(Text("Tempo down"))
            VStack(spacing: 0) {
                caption("Tempo")
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(Int(state.settings.tempo))").font(.system(size: compact ? 20 : 24, weight: .black, design: .rounded)).monospacedDigit()
                    Text("BPM").font(.system(size: 10, weight: .heavy)).opacity(0.6)
                }
            }
            .frame(minWidth: compact || stacked ? 60 : 80)
            .accessibilityElement(children: .combine)
            stepButton("plus") { state.nudgeTempo(1) }.accessibilityLabel(Text("Tempo up"))
            Button { state.tapTempo() } label: {
                VStack(spacing: 0) {
                    Text("TAP").font(.system(size: compact ? 12 : 14, weight: .black, design: .rounded))
                    Text(state.tapCount == 0 ? "tempo" : (state.tapCount < 3 ? "\(state.tapCount)/3" : "✓"))
                        .font(.system(size: 9, weight: .heavy))
                }
                .foregroundStyle(.black)
                .frame(width: compact ? 50 : 58, height: height - 12)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(state.tapCount > 0 ? Color.white : Color(PadColors.ring)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Tap tempo"))
            .accessibilityHint(Text("Tap 3 or more times to the beat to set the tempo"))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(minHeight: height)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .black))
                .frame(width: compact || stacked ? 32 : 40, height: height - 12)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x2A2D34)))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            state.nudgeTempo(icon == "plus" ? 10 : -10)
        })
    }

    private var recordButton: some View {
        Button { state.toggleRecording() } label: {
            HStack(spacing: 8) {
                Circle().fill(state.isRecording ? Color.white : Color(hex: 0xFF3B4E)).frame(width: 14, height: 14)
                VStack(alignment: .leading, spacing: 0) {
                    caption(state.isRecording ? "Recording" : "Record")
                    if let start = state.recordingStarted {
                        TimelineView(.periodic(from: start, by: 1)) { ctx in
                            Text(Self.format(ctx.date.timeIntervalSince(start)))
                                .font(.system(size: compact ? 15 : 17, weight: .black, design: .monospaced))
                        }
                    } else {
                        Text("REC").font(.system(size: compact ? 15 : 17, weight: .black, design: .rounded))
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(state.isRecording ? Color(hex: 0xE5243A) : Color(hex: 0x1C1E23)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(hex: 0xFF3B4E).opacity(state.isRecording ? 0 : 0.7), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(state.isRecording ? "Stop recording" : "Record"))
    }

    private func toggle(icon: String, title: LocalizedStringKey, on: Bool, tint: UIColor = PadColors.ring,
                        wide: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: compact ? 15 : 17, weight: .bold))
                Text(title).font(.system(size: compact ? 9 : 10, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(on ? Color.black : Color.white.opacity(0.9))
            .padding(.horizontal, 10)
            .frame(minWidth: compact ? 58 : 70, maxWidth: wide ? .infinity : nil, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Color(tint) : Color(hex: 0x1C1E23)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// Paylaşım ekranı (AirDrop, Mesajlar, Dosyalar…)
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Üst panelin sayfaları ve uyarıları (iki düzende ortak)
private struct BarSheets: ViewModifier {
    @ObservedObject var state: AppState
    @Binding var naming: Bool
    @Binding var newName: String
    @Binding var errorText: String?
    @Binding var shareURL: URL?
    @Binding var importing: Bool
    @Binding var showHelp: Bool

    func body(content: Content) -> some View {
        content
    
            .sheet(isPresented: $showHelp) { HelpSheet() }
            .alert("Save Kit As", isPresented: $naming) {
                TextField("Kit name", text: $newName)
                Button("Save") { state.saveKitAs(newName) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Saves this kit with all your pad sounds under a new name.")
            }
            .alert("Kit", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorText ?? "") }
            .sheet(item: Binding(get: { shareURL.map(ShareItem.init) }, set: { if $0 == nil { shareURL = nil } })) { item in
                ActivityView(items: [item.url])
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                guard url.pathExtension.lowercased() == "midikit" else {
                    errorText = String(localized: "Choose a .midikit file.")
                    return
                }
                Task {
                    do { try await state.importKit(from: url) } catch { errorText = String(localized: "This kit file could not be opened.") }
                }
            }
    }
}
