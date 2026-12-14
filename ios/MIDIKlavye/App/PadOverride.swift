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
