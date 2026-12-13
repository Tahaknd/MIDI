import AVFoundation
import MIDICore

struct SoundItem: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var rootNote: Int
    var loop: Bool
    var trim: Double
    var fileName: String
    var created: Date
    var duration: Double
}

enum SampleError: LocalizedError {
    case empty
    var errorDescription: String? { String(localized: "This audio file could not be read.") }
}

/// Kullanıcı sesleri: Application Support/Sounds içinde dosya + sounds.json
@MainActor
final class SampleLibrary: ObservableObject {
    @Published private(set) var items: [SoundItem] = []
    @Published private(set) var failed: Set<UUID> = []
    private var buffers: [UUID: SampleData] = [:]
    /// Silinen sesler çalıyor olabilir: bellekleri uygulama kapanana kadar tutulur
    private var graveyard: [SampleData] = []
    let folder: URL
    static let maxSeconds = 120.0

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        load()
    }

    private var indexURL: URL { folder.appendingPathComponent("sounds.json") }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([SoundItem].self, from: data) else { return }
        items = list
        for item in list {
            let url = folder.appendingPathComponent(item.fileName)
            Task.detached(priority: .userInitiated) {
                let decoded = try? SampleLibrary.decodeFile(url)
                await MainActor.run {
                    if let decoded { self.buffers[item.id] = decoded } else { self.failed.insert(item.id) }
                }
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: indexURL, options: .atomic) }
    }

    nonisolated static func decodeFile(_ url: URL) throws -> SampleData {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let maxFrames = AVAudioFramePosition(format.sampleRate * maxSeconds)
        let frames = AVAudioFrameCount(min(file.length, maxFrames))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { throw SampleError.empty }
        try file.read(into: buffer, frameCount: frames)
        let n = Int(buffer.frameLength)
        let channels = Int(format.channelCount)
        guard n > 0, let ch = buffer.floatChannelData else { throw SampleError.empty }
        var mono = [Float](repeating: 0, count: n)
        for c in 0..<channels {
            let p = ch[c]
            for i in 0..<n { mono[i] += p[i] }
        }
        if channels > 1 {
            let k = 1 / Float(channels)
            for i in 0..<n { mono[i] *= k }
        }
        return SampleData(samples: mono, sampleRate: format.sampleRate)
    }

    // MARK: Ekleme

    @discardableResult
    func importFile(_ url: URL) async throws -> SoundItem {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let id = UUID()
        let ext = url.pathExtension.isEmpty ? "audio" : url.pathExtension
        let dest = folder.appendingPathComponent("\(id.uuidString).\(ext)")
        try FileManager.default.copyItem(at: url, to: dest)
        let name = url.deletingPathExtension().lastPathComponent
        let root = Theory.guessRootNote(fromFileName: url.lastPathComponent) ?? 60
        return try await add(id: id, file: dest, name: name, root: root, autoTrim: false)
    }

    @discardableResult
    func addRecording(at temp: URL) async throws -> SoundItem {
        let id = UUID()
        let dest = folder.appendingPathComponent("\(id.uuidString).m4a")
        try FileManager.default.moveItem(at: temp, to: dest)
        let n = items.filter { $0.name.hasPrefix(String(localized: "Recording")) }.count + 1
        return try await add(id: id, file: dest, name: String(localized: "Recording \(n)"), root: 60, autoTrim: true)
    }

    private func add(id: UUID, file: URL, name: String, root: Int, autoTrim: Bool) async throws -> SoundItem {
        do {
            let data = try await Task.detached(priority: .userInitiated) { try SampleLibrary.decodeFile(file) }.value
            let item = SoundItem(id: id, name: name, rootNote: root, loop: false,
                                 trim: autoTrim ? Theory.detectStart(data) : 0,
                                 fileName: file.lastPathComponent, created: Date(), duration: data.duration)
            buffers[id] = data
            items.append(item)
            save()
            return item
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }

    // MARK: Düzenleme

    func update(_ item: SoundItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i] = item
        save()
    }

    func remove(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: i)
        if let b = buffers.removeValue(forKey: id) { graveyard.append(b) }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(item.fileName))
        save()
    }

    func item(_ id: UUID) -> SoundItem? { items.first { $0.id == id } }

    func playback(_ id: UUID, oneShot: Bool = false) -> SamplePlayback? {
        guard let item = item(id), let data = buffers[id] else { return nil }
        return SamplePlayback(data: data, rootNote: item.rootNote, loop: item.loop, trimSeconds: item.trim, oneShot: oneShot)
    }

    var storageBytes: Int64 {
        items.reduce(0) { sum, item in
            let url = folder.appendingPathComponent(item.fileName)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            return sum + size
        }
    }
}
