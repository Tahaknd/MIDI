import Foundation

public enum PadSource: Codable, Hashable, Sendable {
    case drum(DrumID)
    case synth(SynthPresetID)
    case sample(UUID)
}

public enum PadMode: String, Codable, CaseIterable, Sendable {
    case oneShot, hold
}

public enum PadStyle: String, Codable, CaseIterable, Sendable {
    case rubber, arcade, grid, neon, flat
}

public enum PadLayout: String, Codable, CaseIterable, Sendable {
    case fourByFour, eightByEight
}

public struct Pad: Codable, Hashable, Sendable {
    public var source: PadSource
    public var note: Int
    public var mode: PadMode
    public var color: Int  // 0..<16 palet indeksi

    public init(source: PadSource, note: Int, mode: PadMode, color: Int) {
        self.source = source
        self.note = note
        self.mode = mode
        self.color = color
    }

    /// Harici MIDI'ye gönderilecek nota
    public var midiNote: Int {
        if case .drum(let d) = source { return d.gmNote }
        return note
    }

    public var isDrum: Bool {
        if case .drum = source { return true }
        return false
    }
}

public enum PadBank {
    public static let names = ["A", "B", "C", "D"]
    public static let padsPerBank = 16
    public static let total = 64

    public static func label(_ index: Int) -> String {
        "\(names[index / padsPerBank])\(index % padsPerBank + 1)"
    }

    /// Varsayılan 64 pad: A davul, B pluck (pentatonik), C elektrik piyano (Do majör), D bas (kromatik)
    public static func defaults() -> [Pad] {
        var pads: [Pad] = []
        let drums: [DrumID] = [.kick, .snare, .hat, .openhat, .kick808, .clap, .rim, .snap,
                               .tomlo, .tommid, .tomhi, .crash, .conga, .shaker, .cowbell, .ride]
        for (i, d) in drums.enumerated() {
            pads.append(Pad(source: .drum(d), note: d.gmNote, mode: .oneShot, color: i))
        }
        let penta = [48, 50, 52, 55, 57, 60, 62, 64, 67, 69, 72, 74, 76, 79, 81, 84]
        for (i, n) in penta.enumerated() { pads.append(Pad(source: .synth(.pluck), note: n, mode: .hold, color: i)) }
        let major = [48, 50, 52, 53, 55, 57, 59, 60, 62, 64, 65, 67, 69, 71, 72, 74]
        for (i, n) in major.enumerated() { pads.append(Pad(source: .synth(.epiano), note: n, mode: .hold, color: i)) }
        for i in 0..<16 { pads.append(Pad(source: .synth(.bass), note: 36 + i, mode: .hold, color: i)) }
        return pads
    }

    /// Ekrandaki ızgara: satırlar yukarıdan aşağı, her hücre bir pad indeksi.
    /// Pad 1 sol alt köşededir (donanım pad cihazlarındaki gibi).
    public static func grid(layout: PadLayout, bank: Int, wide: Bool) -> [[Int]] {
        let b = bank * padsPerBank
        switch layout {
        case .eightByEight:
            // A sol alt, B sağ alt, C sol üst, D sağ üst
            return (0..<8).map { r in
                (0..<8).map { c in
                    let bk = (r < 4 ? 2 : 0) + (c >= 4 ? 1 : 0)
                    return bk * padsPerBank + (3 - r % 4) * 4 + c % 4
                }
            }
        case .fourByFour:
            if wide {
                return [(8..<16).map { b + $0 }, (0..<8).map { b + $0 }]
            }
            return [3, 2, 1, 0].map { r in (0..<4).map { c in b + r * 4 + c } }
        }
    }
}
