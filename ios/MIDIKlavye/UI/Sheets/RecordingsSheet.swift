import SwiftUI

/// Kaydedilen performanslar: dinle, paylaş, yeniden adlandır, sil
struct RecordingsSheet: View {
    @ObservedObject var store: RecordingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: RecordingsStore.Item?
    @State private var newName = ""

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
                    Text(TransportBar.format(item.duration))
                    Text("·")
                    Text(item.date, style: .date)
                }
                .font(.caption).foregroundStyle(.secondary)
                if playing { ProgressView(value: store.progress).tint(Color(PadColors.ring)) }
            }
            Spacer()
            ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up").font(.system(size: 18)) }
                .accessibilityLabel(Text("Share"))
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
}
