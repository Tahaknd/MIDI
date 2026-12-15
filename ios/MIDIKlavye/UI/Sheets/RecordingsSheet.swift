import SwiftUI

/// Kaydedilen performanslar: dinle, paylaş, yeniden adlandır, sil
struct RecordingsSheet: View {
    @ObservedObject var store: RecordingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: RecordingsStore.Item?
    @State private var newName = ""
    @State private var exporting: URL?
    @State private var exportProgress: Double = 0
    @State private var exportTask: Task<Void, Never>?
    @State private var videoURL: URL?
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "record.circle").font(.system(size: 44)).foregroundStyle(Color(hex: 0xFF3B4E))
                        Text("No recordings yet").font(.headline)
                        Text("Tap REC, play your loops and pads, then tap again. Everything you hear is saved here.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(32)
                } else {
                    List {
                        ForEach(store.items) { item in row(item) }
                            .onDelete { idx in idx.map { store.items[$0] }.forEach(store.delete) }
                    }
                }
            }
            .navigationTitle("Recordings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Save") { if let r = renaming { store.rename(r, to: newName) }; renaming = nil }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .alert("Video", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(exportError ?? "") }
            .sheet(item: Binding(get: { videoURL.map(VideoItem.init) }, set: { if $0 == nil { videoURL = nil } }), onDismiss: { ReviewPrompter.record(.videoShared) }) { v in
                ActivityView(items: [v.url])
            }
            .overlay {
                if exporting != nil {
                    VStack(spacing: 14) {
                        Image(systemName: "film.stack").font(.system(size: 36)).foregroundStyle(Color(PadColors.ring))
                        Text("Creating video…").font(.headline)
                        ProgressView(value: exportProgress).tint(Color(PadColors.ring)).frame(width: 220)
                        Text("\(Int(exportProgress * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Button("Cancel", role: .cancel) { exportTask?.cancel() }
                    }
                    .padding(28)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.regularMaterial))
                }
            }
        }
        .onDisappear { store.stop() }
    }

    private func row(_ item: RecordingsStore.Item) -> some View {
        let playing = store.playingURL == item.url
        return HStack(spacing: 12) {
            Button { store.toggle(item) } label: {
                Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Color(PadColors.ring))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(playing ? "Stop" : "Play"))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.body.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(ControlBar.format(item.duration))
                    Text("·")
                    Text(item.date, style: .date)
                }
                .font(.caption).foregroundStyle(.secondary)
                if playing { ProgressView(value: store.progress).tint(Color(PadColors.ring)) }
            }
            Spacer()
            Button { makeVideo(item) } label: {
                Label("Video", systemImage: "film").font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(Color(PadColors.ring).opacity(0.18)))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color(PadColors.ring))
            .disabled(exporting != nil)
            .accessibilityLabel(Text("Share as video"))
            ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up").font(.system(size: 18)) }
                .accessibilityLabel(Text("Share audio"))
            Menu {
                Button { newName = item.name; renaming = item } label: { Label("Rename", systemImage: "pencil") }
                Button(role: .destructive) { store.delete(item) } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 18))
            }
            .accessibilityLabel(Text("More"))
        }
        .padding(.vertical, 4)
    }

    private func makeVideo(_ item: RecordingsStore.Item) {
        store.stop()
        exporting = item.url
        exportProgress = 0
        let log = PerformanceLog.load(for: item.url)
        exportTask = Task {
            do {
                let url = try await VideoExporter.export(audio: item.url, log: log, title: item.name) { p in
                    Task { @MainActor in exportProgress = p }
                }
                exporting = nil
                videoURL = url
            } catch is CancellationError {
                exporting = nil
            } catch {
                exporting = nil
                exportError = error.localizedDescription
            }
        }
    }
}

private struct VideoItem: Identifiable {
    let url: URL
    var id: String { url.path }
}
