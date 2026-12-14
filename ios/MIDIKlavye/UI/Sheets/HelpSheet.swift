import SwiftUI
import MIDICore

/// Her kontrolün ne işe yaradığını anlatan yardım ekranı
struct HelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var state: AppState

    private struct Item: Identifiable {
        let icon: String
        let color: UIColor
        let title: LocalizedStringKey
        let text: LocalizedStringKey
        var id: String { icon + "\(title)" }
    }

    private var top: [Item] {
        [
            Item(icon: "music.note.list", color: .white, title: "Style",
                 text: "Choose a music style. Every style fills the 64 pads with its own drums, bass, chords and melodies. My Kit starts empty for your own sounds."),
            Item(icon: "play.fill", color: PadColors.column(3), title: "Play / Stop",
                 text: "Play starts the first row of loops. Stop silences everything."),
            Item(icon: "speedometer", color: .white, title: "Tempo (BPM)",
                 text: "How fast the music plays (beats per minute). − and + change it by 1, hold them to change it by 10."),
            Item(icon: "hand.tap.fill", color: PadColors.ring, title: "TAP",
                 text: "Tap it 3 or more times to the beat of a song you hear: the tempo is set to your taps."),
            Item(icon: "metronome.fill", color: .white, title: "Metronome",
                 text: "Turns on a click on every beat, so you can play in time. The first beat of each bar sounds higher."),
            Item(icon: "record.circle", color: UIColor(hex: 0xFF3B4E), title: "REC",
                 text: "Records everything you hear as an audio file. Tap again to stop. Find it in Recordings."),
            Item(icon: "tray.full.fill", color: .white, title: "Recordings",
                 text: "Listen to, rename, share or delete your recordings. Video turns a recording into a vertical video with the glowing pads, ready for TikTok and Reels."),
            Item(icon: "slider.horizontal.3", color: PadColors.column(7), title: "Edit Pads",
                 text: "Tap it, then tap any pad to put your own sound on it: import a file, record with the mic or pick a drum. You can also cut, change the pitch and play mode."),
        ]
    }

    private var pads: [Item] {
        [
            Item(icon: "square.grid.3x3.fill", color: PadColors.column(0), title: "Pads",
                 text: "Each column is one instrument (its name is on top). The first 6 columns are loops: tap a pad to start it, tap again to stop. It starts on the next bar, in time; one pad plays per column. The last 2 columns, Hits and FX, play once per tap."),
            Item(icon: "stop.fill", color: PadColors.column(2), title: "Column names",
                 text: "Tap a column name to stop that instrument."),
            Item(icon: "play.circle.fill", color: PadColors.ring, title: "▶1 … ▶8",
                 text: "Starts the whole row at once: all instruments of that row together."),
        ]
    }

    private var bottom: [Item] {
        [
            Item(icon: "repeat.circle.fill", color: UIColor(hex: 0xFF5470), title: "Looper",
                 text: "Tap Record Loop and play pads: after 1, 2, 4 or 8 bars, what you played repeats by itself. Tap Add Layer to play more on top. Undo removes the last layer, Clear removes everything."),
            Item(icon: "line.diagonal", color: PadColors.column(2), title: "Filter",
                 text: "Makes the sound darker and muffled, like music behind a wall. Slide it up and back down for a build-up and drop."),
            Item(icon: "repeat", color: PadColors.column(4), title: "Delay",
                 text: "Adds an echo that repeats in time with the tempo."),
            Item(icon: "dot.radiowaves.left.and.right", color: PadColors.column(5), title: "Reverb",
                 text: "Adds room sound, as if you were playing in a big hall."),
            Item(icon: "slider.vertical.3", color: .white, title: "Mixer",
                 text: "Sets how loud each column is. Turn the drums down, or press M to silence an instrument."),
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Top bar") { ForEach(top) { row($0) } }
                Section("Pad grid") { ForEach(pads) { row($0) } }
                Section("Bottom bar") { ForEach(bottom) { row($0) } }
                Section {
                    Button("Show the intro again") {
                        dismiss()
                        state.showOnboarding = true
                    }
                }
            }
            .navigationTitle("How it works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func row(_ i: Item) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: i.icon).font(.system(size: 20, weight: .bold)).foregroundStyle(Color(i.color))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(i.title).font(.headline)
                Text(i.text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
