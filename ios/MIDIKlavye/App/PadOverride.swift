import Foundation
import MIDICore

/// Kullanıcının bir soundpad padine verdiği ayar (kitin orijinal sesinin yerine geçer)
struct PadOverride: Codable, Hashable {
    enum Source: Codable, Hashable {
        case empty
        case sample(UUID)
        case drum(DrumID)
    }
    enum PlayMode: String, Codable, CaseIterable {
        case oneShot, hold, loop
    }

    var source: Source
    var mode: PlayMode = .oneShot
    var color: Int?            // PadColors indeksi; nil = sütun rengi
    // ses düzenleme (yalnızca kullanıcı sesleri)
    var start: Double = 0      // 0...1
    var end: Double = 1        // 0...1
    var gain: Float = 1        // 0...1
    var pitch: Int = 0         // yarım ses
    var reverse = false

    init(source: Source, mode: PlayMode = .oneShot, color: Int? = nil) {
        self.source = source
        self.mode = mode
        self.color = color
    }

    // eski kayıtlarda olmayan alanlar varsayılan değeri alır
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decode(Source.self, forKey: .source)
        mode = (try? c.decodeIfPresent(PlayMode.self, forKey: .mode)) ?? .oneShot
        color = try? c.decodeIfPresent(Int.self, forKey: .color)
        start = (try? c.decodeIfPresent(Double.self, forKey: .start)) ?? 0
        end = (try? c.decodeIfPresent(Double.self, forKey: .end)) ?? 1
        gain = (try? c.decodeIfPresent(Float.self, forKey: .gain)) ?? 1
        pitch = (try? c.decodeIfPresent(Int.self, forKey: .pitch)) ?? 0
        reverse = (try? c.decodeIfPresent(Bool.self, forKey: .reverse)) ?? false
    }

    static func key(kit: String, column: Int, row: Int) -> String { "\(kit).\(column).\(row)" }
}

enum PadOverrideStore {
    static let storageKey = "padOverrides.v1"

    static func load() -> [String: PadOverride] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let v = try? JSONDecoder().decode([String: PadOverride].self, from: data) else { return [:] }
        return v
    }

    static func save(_ v: [String: PadOverride]) {
        if let data = try? JSONEncoder().encode(v) { UserDefaults.standard.set(data, forKey: storageKey) }
    }
}

/// Izgarada bir padin o anki görünümü
struct PadFace: Equatable {
    var color: Int          // PadColors indeksi
    var label: String
    var empty: Bool
    var custom: Bool
}

/// Kullanıcının kaydettiği kit: bir hazır kitin üstüne kendi pad ayarları
struct UserKit: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var baseID: String
    var tempo: Double

    static let storageKey = "userKits.v1"

    static func load() -> [UserKit] {
        guard let d = UserDefaults.standard.data(forKey: storageKey),
              let v = try? JSONDecoder().decode([UserKit].self, from: d) else { return [] }
        return v
    }

    static func save(_ v: [UserKit]) {
        if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: storageKey) }
    }
}

/// Paylaşılabilir kit dosyası (.midikit): ayarlar + içindeki kullanıcı sesleri
struct KitPackage: Codable {
    struct Sound: Codable {
        var id: UUID
        var name: String
        var ext: String
        var data: Data
    }
    var format = 1
    var name: String
    var baseID: String
    var tempo: Double
    var overrides: [String: PadOverride]   // "sütun.satır"
    var sounds: [Sound]
}

/// Mikser kanalı
struct MixChannel: Codable, Equatable {
    var gain: Float = 0.85
    var muted = false
}
