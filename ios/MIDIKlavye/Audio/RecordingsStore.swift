import AVFoundation
import Foundation

/// Kaydedilen performanslar (Documents/Recordings/*.m4a): listeleme, çalma, yeniden adlandırma, silme
@MainActor
final class RecordingsStore: NSObject, ObservableObject, AVAudioPlayerDelegate {
    struct Item: Identifiable, Hashable {
        let url: URL
        let date: Date
        let duration: TimeInterval
        var id: URL { url }
        var name: String { url.deletingPathExtension().lastPathComponent }
    }

    @Published private(set) var items: [Item] = []
    @Published private(set) var playingURL: URL?
    @Published private(set) var progress: Double = 0

    private var player: AVAudioPlayer?
    private var timer: Timer?

    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        reload()
    }

    func newURL() -> URL {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let base = String(localized: "Recording") + " " + f.string(from: Date())
        return Self.folder.appendingPathComponent(base).appendingPathExtension("m4a")
    }

    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        items = urls.filter { $0.pathExtension == "m4a" }.map { url in
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
            let dur = (try? AVAudioPlayer(contentsOf: url).duration) ?? 0
            return Item(url: url, date: date, duration: dur)
        }
        .filter { $0.duration > 0.2 }
        .sorted { $0.date > $1.date }
    }

    func toggle(_ item: Item) {
        if playingURL == item.url { stop(); return }
        stop()
        guard let p = try? AVAudioPlayer(contentsOf: item.url) else { return }
        p.delegate = self
        p.play()
        player = p
        playingURL = item.url
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let p = self.player, p.duration > 0 else { return }
                self.progress = p.currentTime / p.duration
            }
        }
    }

    func stop() {
        player?.stop()
        player = nil
        timer?.invalidate()
        timer = nil
        playingURL = nil
        progress = 0
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }

    func rename(_ item: Item, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        guard !clean.isEmpty else { return }
        if playingURL == item.url { stop() }
        let dest = Self.folder.appendingPathComponent(clean).appendingPathExtension("m4a")
        guard !FileManager.default.fileExists(atPath: dest.path) else { return }
        try? FileManager.default.moveItem(at: item.url, to: dest)
        try? FileManager.default.moveItem(at: PerformanceLog.url(for: item.url), to: PerformanceLog.url(for: dest))
        reload()
    }

    func delete(_ item: Item) {
        if playingURL == item.url { stop() }
        try? FileManager.default.removeItem(at: item.url)
        try? FileManager.default.removeItem(at: PerformanceLog.url(for: item.url))
        reload()
    }
}
