import Foundation

/// Kayıt sırasında padlerin görünümü: videoyu bundan çizeriz.
struct PerformanceLog: Codable {
    struct Face: Codable, Equatable {
        var color: Int
        var label: String
        var empty: Bool
    }
    struct Frame: Codable {
        var t: Double            // kayıt başından saniye
        var sounding: [Int?]     // sütun başına çalan satır
        var beat: Double         // 16'lık konum (nabız için)
        var running: Bool
    }
    struct Hit: Codable {
        var t: Double
        var column: Int
        var row: Int
    }
    struct FaceChange: Codable {
        var t: Double
        var faces: [Face]        // 64, satır öncelikli
    }

    var kitName: String
    var tempo: Double
    var frames: [Frame] = []
    var hits: [Hit] = []
    var faces: [FaceChange] = []

    static func url(for audio: URL) -> URL {
        audio.deletingPathExtension().appendingPathExtension("perf.json")
    }

    static func load(for audio: URL) -> PerformanceLog? {
        guard let d = try? Data(contentsOf: url(for: audio)) else { return nil }
        return try? JSONDecoder().decode(PerformanceLog.self, from: d)
    }

    func save(for audio: URL) {
        if let d = try? JSONEncoder().encode(self) { try? d.write(to: PerformanceLog.url(for: audio), options: .atomic) }
    }

    func faces(at t: Double) -> [Face] {
        faces.last(where: { $0.t <= t })?.faces ?? faces.first?.faces ?? []
    }

    /// t anına en yakın (önceki) kare; ikili arama
    func frame(at t: Double) -> Frame? {
        guard !frames.isEmpty else { return nil }
        var lo = 0, hi = frames.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if frames[mid].t <= t { lo = mid } else { hi = mid - 1 }
        }
        return frames[lo]
    }
}
