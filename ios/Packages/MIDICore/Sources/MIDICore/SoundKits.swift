import Foundation

/// Soundpad ızgarasındaki sütunlar (Launchpad / Drum Pad Machine mantığı)
public enum KitColumn: Int, CaseIterable, Sendable {
    case drums, perc, bass, chords, lead, texture, hits, fx

    /// Bu sütundaki loop'ların çaldığı iz (her sütunun kendi izi var)
    public var track: Int { rawValue }
    /// Hazır kitlerde bu sütun loop mu çalar
    public var isLoopColumn: Bool { rawValue < 6 }
}

public struct KitPad: Hashable, Sendable {
    public enum Action: Hashable, Sendable {
        case loop(SeqLoop)
        case oneShot([SeqNote])   // adım 0'dan çalınır; süre 16'lık cinsinden
        case empty
    }
    public var label: String
    public var action: Action
}

/// Bir müzik türüne ait hazır ses kiti: 8 sütun × 8 satır
public struct SoundKit: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let bpm: Double
    public let swing: Double
    public let keyName: String
    /// pads[sütun][satır]; satır 0 en üstte
    public let pads: [[KitPad]]

    public func pad(column: Int, row: Int) -> KitPad { pads[column][row] }

    public init(id: String, name: String, bpm: Double, swing: Double, keyName: String, pads: [[KitPad]]) {
        self.id = id
        self.name = name
        self.bpm = bpm
        self.swing = swing
        self.keyName = keyName
        self.pads = pads
    }
}

// MARK: - Tür tanımları

struct Chord {
    var root: Int          // MIDI nota (orta oktav civarı)
    var tones: [Int]       // kökten aralıklar
    var name: String
}

private enum Q {
    static let min = [0, 3, 7], maj = [0, 4, 7], min7 = [0, 3, 7, 10], maj7 = [0, 4, 7, 11]
    static let dom7 = [0, 4, 7, 10], min9 = [0, 3, 7, 10, 14], sus2 = [0, 2, 7], maj9 = [0, 4, 7, 11, 14]
}

struct Genre {
    var id: String
    var name: String
    var bpm: Double
    var swing: Double
    var keyName: String
    var scaleRoot: Int
    var scale: [Int]
    var progression: [Chord]                 // her akor 1 ölçü, 4 ölçü
    var kicks: [String]                      // 32 karakter (2 ölçü) veya 16
    var snares: [(DrumID, String)]
    var hats: [(DrumID, String)]
    var percs: [[(DrumID, String)]]          // 8 perküsyon katmanı
    var bassRhythms: [String]                // 8 adet, 16 karakter: x kök, o beşli, ^ oktav, - uzat
    var bassOctave: Int                      // kök notaya eklenecek
    var bassLong: Bool                       // 808 tarzı uzun notalar
    var chordSounds: [SynthPresetID]         // 8 satır için
    var leadSounds: [SynthPresetID]
    var textureSounds: [SynthPresetID]
    var hits: [DrumID]                       // 6 one-shot davul
    var halfTime: Bool
}

// MARK: - Kit üretimi

public enum SoundKits {
    public static let customID = "mykit"
    /// Hazır türler + kullanıcının sıfırdan doldurduğu boş kit
    public static let all: [SoundKit] = genres.map(build) + [
        SoundKit(id: customID, name: "My Kit", bpm: 100, swing: 0, keyName: "",
                 pads: Array(repeating: Array(repeating: KitPad(label: "", action: .empty), count: 8), count: 8)),
    ]

    public static func kit(_ id: String) -> SoundKit { all.first { $0.id == id } ?? all[0] }

    static func build(_ g: Genre) -> SoundKit {
        var rng = KitRandom(seed: UInt64(g.id.unicodeScalars.reduce(7) { $0 &* 31 &+ Int($1.value) }))
        var cols: [[KitPad]] = []
        cols.append((0..<8).map { drums(g, row: $0) })
        cols.append((0..<8).map { perc(g, row: $0) })
        cols.append((0..<8).map { bass(g, row: $0) })
        cols.append((0..<8).map { chords(g, row: $0) })
        cols.append((0..<8).map { lead(g, row: $0, rng: &rng) })
        cols.append((0..<8).map { texture(g, row: $0, rng: &rng) })
        cols.append(hits(g))
        cols.append(fx(g))
        return SoundKit(id: g.id, name: g.name, bpm: g.bpm, swing: g.swing, keyName: g.keyName, pads: cols)
    }

    // MARK: Desen yardımcıları

    /// "x..o" → notalar. X=1.0, x=0.85, o=0.5 (ghost). Desen `steps` uzunluğuna tekrarlanır.
    static func pattern(_ p: String, _ d: DrumID, steps: Int, gain: Float = 1) -> [SeqNote] {
        let chars = Array(p)
        guard !chars.isEmpty else { return [] }
        var out: [SeqNote] = []
        for s in 0..<steps {
            let c = chars[s % chars.count]
            let v: Float
            switch c {
            case "X": v = 1
            case "x": v = 0.85
            case "o": v = 0.5
            default: continue
            }
            // küçük insansı oynama
            let h = Float((s * 7 + Int(d.gmNote)) % 5) * 0.02
            out.append(SeqNote(step: s, note: d.gmNote, velocity: min(1, (v - h) * gain), sound: .drum(d)))
        }
        return out
    }

    static func chord(_ g: Genre, bar: Int) -> Chord { g.progression[bar % g.progression.count] }

    // MARK: Sütunlar

    static func drums(_ g: Genre, row: Int) -> KitPad {
        let steps = 32
        let kick = g.kicks[row % g.kicks.count]
        let snare = g.snares[(row / 2) % g.snares.count]
        let hat = g.hats[(row + row / 4) % g.hats.count]
        var notes = pattern(kick, g.halfTime ? .kick808 : .kick, steps: steps)
        if g.halfTime { notes += pattern(kick, .kick, steps: steps, gain: 0.55) }
        notes += pattern(snare.1, snare.0, steps: steps)
        notes += pattern(hat.1, hat.0, steps: steps, gain: 0.8)
        if row >= 6 {
            // dolgu: ikinci ölçünün sonu
            let fill: [(Int, DrumID)] = row == 6 ? [(28, .snare), (29, .snare), (30, .snare), (31, .snare)]
                                                 : [(26, .tomhi), (28, .tommid), (30, .tomlo), (31, .tomlo)]
            notes.removeAll { $0.step >= 28 && ($0.sound == .drum(snare.0)) }
            for (s, d) in fill { notes.append(SeqNote(step: s, note: d.gmNote, velocity: 0.6 + Float(s - 26) * 0.06, sound: .drum(d))) }
        }
        if row == 3 || row == 7 { notes.append(SeqNote(step: 0, note: 49, velocity: 0.7, sound: .drum(.crash))) }
        return KitPad(label: "\(row + 1)", action: .loop(SeqLoop(steps: steps, notes: notes)))
    }

    static func perc(_ g: Genre, row: Int) -> KitPad {
        let layers = g.percs[row % g.percs.count]
        var notes: [SeqNote] = []
        for (d, p) in layers { notes += pattern(p, d, steps: 32, gain: 0.75) }
        return KitPad(label: "\(row + 1)", action: .loop(SeqLoop(steps: 32, notes: notes)))
    }

    static func bass(_ g: Genre, row: Int) -> KitPad {
        let rhythm = Array(g.bassRhythms[row % g.bassRhythms.count])
        var notes: [SeqNote] = []
        for bar in 0..<4 {
            let c = chord(g, bar: bar)
            let root = c.root + g.bassOctave
            var s = 0
            while s < 16 {
                let ch = rhythm[s % rhythm.count]
                var note: Int?
                switch ch {
                case "x": note = root
                case "o": note = root + 7
                case "^": note = root + 12
                case "b": note = root + (c.tones.contains(3) ? 3 : 4) + 12
                default: break
                }
                if let n = note {
                    var len = 1
                    while s + len < 16, rhythm[(s + len) % rhythm.count] == "-" { len += 1 }
                    if g.bassLong && len == 1 { len = 2 }
                    notes.append(SeqNote(step: bar * 16 + s, length: Double(len) * 0.95, note: n,
                                         velocity: s % 4 == 0 ? 0.95 : 0.8, sound: .synth(.bass)))
                }
                s += 1
            }
        }
        return KitPad(label: "\(row + 1)", action: .loop(SeqLoop(steps: 64, notes: notes)))
    }

    /// Kök pozisyonundan yakın ses yürütmesi (voice leading) ile akor notaları
    static func voicing(_ c: Chord, octave: Int = 0, spread: Bool = false) -> [Int] {
        var notes = c.tones.map { c.root + $0 + octave }
        // akorları 55...72 aralığına sıkıştır
        notes = notes.map { n in
            var x = n
            while x > 74 + octave { x -= 12 }
            while x < 52 + octave { x += 12 }
            return x
        }.sorted()
        if spread, let first = notes.first { notes[0] = first - 12 }
        return notes
    }

    static func chords(_ g: Genre, row: Int) -> KitPad {
        let sound = g.chordSounds[row % g.chordSounds.count]
        var notes: [SeqNote] = []
        func add(_ bar: Int, _ step: Int, _ len: Double, _ vel: Float, octave: Int = 0, spread: Bool = false) {
            for n in voicing(chord(g, bar: bar), octave: octave, spread: spread) {
                notes.append(SeqNote(step: bar * 16 + step, length: len, note: n, velocity: vel, sound: .synth(sound)))
            }
        }
        for bar in 0..<4 {
            switch row {
            case 0: add(bar, 0, 16, 0.7, spread: true)                                   // uzun akor
            case 1: for s in [4, 12] { add(bar, s, 2, 0.75) }                            // 2 ve 4'te vuruş
            case 2: for s in [2, 6, 10, 14] { add(bar, s, 1.5, 0.8) }                    // offbeat stab
            case 3: for s in stride(from: 0, to: 16, by: 2) { add(bar, s, 1.6, s % 4 == 0 ? 0.8 : 0.6) }
            case 4: for s in [0, 3, 6, 10, 12] { add(bar, s, 2, s == 0 ? 0.85 : 0.65) }  // senkoplu
            case 5:
                // kırık akor (arpej)
                let v = voicing(chord(g, bar: bar))
                let order = [0, 1, 2, 1, 0, 2, 1, 2]
                for (i, s) in stride(from: 0, to: 16, by: 2).enumerated() {
                    let n = v[order[i] % v.count]
                    notes.append(SeqNote(step: bar * 16 + s, length: 2, note: n + 12, velocity: 0.65, sound: .synth(sound)))
                }
            case 6:
                // 16'lık arpej yukarı
                let v = voicing(chord(g, bar: bar)) + voicing(chord(g, bar: bar)).map { $0 + 12 }
                for s in 0..<16 {
                    notes.append(SeqNote(step: bar * 16 + s, length: 0.9, note: v[s % v.count], velocity: s % 4 == 0 ? 0.7 : 0.5, sound: .synth(sound)))
                }
            default: add(bar, 0, 8, 0.7, octave: 12); add(bar, 8, 8, 0.6, octave: 12)    // yüksek pad
            }
        }
        return KitPad(label: chord(g, bar: 0).name + (row > 0 ? " \(row + 1)" : ""), action: .loop(SeqLoop(steps: 64, notes: notes)))
    }

    /// Gamdan, güçlü vuruşlarda akor notasına oturan melodi
    static func lead(_ g: Genre, row: Int, rng: inout KitRandom) -> KitPad {
        let sound = g.leadSounds[row % g.leadSounds.count]
        let density: [[Int]] = [
            [0, 3, 6, 8, 10, 12],
            [0, 2, 4, 6, 8, 10, 12, 14],
            [0, 6, 8, 14],
            [0, 3, 4, 7, 8, 11, 12, 14],
            [0, 1, 2, 4, 8, 9, 10, 12],
            [0, 4, 8, 12],
            [2, 6, 10, 11, 14],
            [0, 2, 3, 6, 8, 10, 11, 14],
        ]
        let rhythm = density[row % density.count]
        let octave = row % 3 == 2 ? 24 : 12
        let scaleNotes: [Int] = (0..<3).flatMap { o in g.scale.map { g.scaleRoot + $0 + o * 12 } }
        var motif: [(Int, Int)] = []   // (adım, nota) 2 ölçü
        var last = scaleNotes.count / 3
        for bar in 0..<2 {
            let c = chord(g, bar: bar)
            for (i, s) in rhythm.enumerated() {
                if s % 8 == 0 {
                    // akor notası
                    let tones = c.tones.map { (c.root + $0) % 12 }
                    let candidates = scaleNotes.indices.filter { tones.contains(scaleNotes[$0] % 12) }
                    last = candidates.min { abs($0 - last) < abs($1 - last) } ?? last
                } else {
                    let stepSize = [-2, -1, -1, 1, 1, 2, 0, 3][Int(rng.next() * 8) % 8]
                    last = min(max(last + stepSize, 2), scaleNotes.count - 3)
                }
                motif.append((bar * 16 + s, scaleNotes[last]))
                _ = i
            }
        }
        var notes: [SeqNote] = []
        for half in 0..<2 {
            for (j, m) in motif.enumerated() {
                let nextStep = j + 1 < motif.count ? motif[j + 1].0 : 32
                var n = m.1 + octave - 12
                // ikinci yarıda son notayı köke çöz
                if half == 1 && j == motif.count - 1 {
                    n = g.scaleRoot + octave
                }
                notes.append(SeqNote(step: half * 32 + m.0, length: Double(min(4, nextStep - m.0)) * 0.9, note: n,
                                     velocity: m.0 % 4 == 0 ? 0.85 : 0.68, sound: .synth(sound)))
            }
        }
        return KitPad(label: "\(row + 1)", action: .loop(SeqLoop(steps: 64, notes: notes)))
    }

    static func texture(_ g: Genre, row: Int, rng: inout KitRandom) -> KitPad {
        let sound = g.textureSounds[row % g.textureSounds.count]
        var notes: [SeqNote] = []
        for bar in 0..<4 {
            let c = chord(g, bar: bar)
            let v = voicing(c, octave: 12)
            switch row % 4 {
            case 0: // uzun yüksek akor
                for n in v { notes.append(SeqNote(step: bar * 16, length: 16, note: n, velocity: 0.45, sound: .synth(sound))) }
            case 1: // çan arpeji 8'lik
                for (i, s) in stride(from: 0, to: 16, by: 2).enumerated() {
                    notes.append(SeqNote(step: bar * 16 + s, length: 1.5, note: v[(i * 2) % v.count] + 12, velocity: 0.45, sound: .synth(sound)))
                }
            case 2: // karşı melodi: akor notası uzun
                notes.append(SeqNote(step: bar * 16, length: 6, note: v[v.count - 1], velocity: 0.55, sound: .synth(sound)))
                notes.append(SeqNote(step: bar * 16 + 8, length: 6, note: v[max(0, v.count - 2)], velocity: 0.5, sound: .synth(sound)))
            default: // kök drone + beşli
                notes.append(SeqNote(step: bar * 16, length: 16, note: c.root, velocity: 0.45, sound: .synth(sound)))
                notes.append(SeqNote(step: bar * 16, length: 16, note: c.root + 7, velocity: 0.35, sound: .synth(sound)))
            }
            if row >= 4 {
                // ikinci set: bir oktav üstte ritmik
                for s in [3, 11] where row % 2 == 0 {
                    notes.append(SeqNote(step: bar * 16 + s, length: 1, note: v[0] + 12, velocity: 0.4, sound: .synth(.pluck)))
                }
            }
        }
        return KitPad(label: "\(row + 1)", action: .loop(SeqLoop(steps: 64, notes: notes)))
    }

    static func hits(_ g: Genre) -> [KitPad] {
        var pads = g.hits.prefix(6).map { d in
            KitPad(label: d.rawValue, action: .oneShot([SeqNote(step: 0, note: d.gmNote, velocity: 0.95, sound: .drum(d))]))
        }
        pads.append(KitPad(label: "crash", action: .oneShot([SeqNote(step: 0, note: 49, velocity: 0.9, sound: .drum(.crash))])))
        pads.append(KitPad(label: "impact", action: .oneShot([
            SeqNote(step: 0, note: 35, velocity: 1, sound: .drum(.kick808)),
            SeqNote(step: 0, note: 49, velocity: 0.8, sound: .drum(.crash)),
            SeqNote(step: 0, length: 8, note: g.scaleRoot - 24, velocity: 0.9, sound: .synth(.bass)),
        ])))
        return pads
    }

    static func fx(_ g: Genre) -> [KitPad] {
        var pads: [KitPad] = []
        for bar in 0..<4 {
            let c = chord(g, bar: bar)
            let notes = voicing(c, octave: 12).map { SeqNote(step: 0, length: 3, note: $0, velocity: 0.85, sound: .synth(g.chordSounds[2])) }
                + [SeqNote(step: 0, length: 3, note: c.root - 12, velocity: 0.8, sound: .synth(.bass))]
            pads.append(KitPad(label: c.name, action: .oneShot(notes)))
        }
        let top = g.scaleRoot + 24
        pads.append(KitPad(label: "rise", action: .oneShot(voicing(g.progression[0], octave: 24).map {
            SeqNote(step: 0, length: 16, note: $0, velocity: 0.6, sound: .synth(.pad)) })))
        pads.append(KitPad(label: "zap", action: .oneShot([SeqNote(step: 0, length: 1, note: top + 12, velocity: 0.8, sound: .synth(.synth))])))
        pads.append(KitPad(label: "bell", action: .oneShot([
            SeqNote(step: 0, length: 4, note: top, velocity: 0.8, sound: .synth(.pluck)),
            SeqNote(step: 0, length: 4, note: top + 7, velocity: 0.6, sound: .synth(.pluck)),
        ])))
        pads.append(KitPad(label: "sub", action: .oneShot([SeqNote(step: 0, length: 8, note: g.scaleRoot - 24, velocity: 1, sound: .synth(.bass))])))
        return pads
    }
}

/// Tekrarlanabilir rastgele sayı (kitler her açılışta aynı olsun)
struct KitRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}

// MARK: - Türler

extension SoundKits {
    static let minor = [0, 2, 3, 5, 7, 8, 10]
    static let dorian = [0, 2, 3, 5, 7, 9, 10]
    static let major = [0, 2, 4, 5, 7, 9, 11]

    static func ch(_ root: Int, _ tones: [Int], _ name: String) -> Chord { Chord(root: root, tones: tones, name: name) }

    static let genres: [Genre] = [
        Genre(
            id: "boombap", name: "Boom Bap", bpm: 90, swing: 0.32, keyName: "A min",
            scaleRoot: 57, scale: minor,
            progression: [ch(57, Q.min7, "Am7"), ch(50, Q.min7, "Dm7"), ch(55, Q.dom7, "G7"), ch(48, Q.maj7, "Cmaj7")],
            kicks: ["x.........x.....x.........x..x..", "x......x..x.....x.....x...x.....",
                    "x.x.......x.....x.........x.....", "x.........xx....x......x..x....."],
            snares: [(.snare, "....x.......x..."), (.snare, "....x.......x..o"), (.clap, "....x.......x...")],
            hats: [(.hat, "x.x.x.x.x.x.x.x."), (.hat, "x.xox.x.x.xox.x."), (.ride, "x.x.x.x.x.x.x.x."), (.hat, "xxxxxxxxxxxxxxxx")],
            percs: [[(.shaker, "x.x.x.x.x.x.x.x.")], [(.rim, "..x...x..x....x.")], [(.openhat, "..x...x...x...x.")],
                    [(.conga, "x..x..x...x.x...")], [(.snap, "....x.......x...")], [(.shaker, "xoxoxoxoxoxoxoxo"), (.rim, "...x.......x....")],
                    [(.cowbell, "x.....x.....x...")], [(.tomlo, "x.......x..x...."), (.tomhi, "......x.......x.")]],
            bassRhythms: ["x-----x---x-----", "x--.x-----x--.o.", "x-------x-----^.", "x--x--x---x-x---",
                          "x---.--x-------.", "x-.x.---x-.o.---", "x---------x-x---", "x--.--x.--x.^.o."],
            bassOctave: -24, bassLong: false,
            chordSounds: [.epiano, .epiano, .piano, .piano, .epiano, .epiano, .pluck, .strings],
            leadSounds: [.piano, .pluck, .epiano, .synth, .piano, .strings, .pluck, .epiano],
            textureSounds: [.strings, .pluck, .pad, .organ, .strings, .pluck, .pad, .organ],
            hits: [.kick, .snare, .clap, .hat, .openhat, .rim], halfTime: false),

        Genre(
            id: "trap", name: "Trap", bpm: 140, swing: 0, keyName: "F min",
            scaleRoot: 53, scale: minor,
            progression: [ch(53, Q.min, "Fm"), ch(49, Q.maj, "Db"), ch(56, Q.maj, "Ab"), ch(51, Q.maj, "Eb")],
            kicks: ["x.....x...x.....x......x.x......", "x.........x..x..x.....x.........",
                    "x.....x.x.......x.......x..x....", "x..x......x.....x.x.......x....."],
            snares: [(.clap, "........x......."), (.snare808, "........x......."), (.clap, "........x.....o.")],
            hats: [(.hat, "x.x.x.x.x.x.x.x."), (.hat, "x.x.x.xxx.x.x.x.xxxxx.x.x.x.xxxx"), (.hat, "xxx.x.x.xxx.x.xx"),
                   (.hat, "x.x.xxx.x.x.x.xxx.xxxxx.x.x.xxxx")],
            percs: [[(.openhat, "......x.......x.")], [(.snap, "....x.......x...")], [(.rim, "...x......x...x.")],
                    [(.shaker, "x.x.x.x.x.x.x.x.")], [(.cowbell, "x.......x..x....")], [(.tomhi, "..........x.x.x.")],
                    [(.openhat, "..x...x...x...x."), (.snap, "....x.......x...")], [(.conga, "x..x..x...x..x..")]],
            bassRhythms: ["x-----x---x-----", "x---------x--x--", "x-----x-x-------", "x---------------",
                          "x-----x---^-----", "x--x------x-----", "x-------x--x-x--", "x-----------x---"],
            bassOctave: -24, bassLong: true,
            chordSounds: [.pad, .strings, .pluck, .pluck, .pluck, .pluck, .pluck, .strings],
            leadSounds: [.pluck, .synth, .pluck, .strings, .piano, .synth, .pluck, .pluck],
            textureSounds: [.pad, .pluck, .strings, .pad, .strings, .pluck, .pad, .pad],
            hits: [.kick808, .snare808, .clap, .hat, .openhat, .snap], halfTime: true),

        Genre(
            id: "house", name: "House", bpm: 124, swing: 0.08, keyName: "D min",
            scaleRoot: 50, scale: dorian,
            progression: [ch(50, Q.min7, "Dm7"), ch(50, Q.min7, "Dm7"), ch(55, Q.dom7, "G7"), ch(53, Q.maj7, "Fmaj7")],
            kicks: ["x...x...x...x...", "x...x...x...x..x", "x...x...x...x...x...x...x..xx...", "x...x...x.x.x..."],
            snares: [(.clap, "....x.......x..."), (.clap, "....x.......x.o."), (.snare, "....x.......x...")],
            hats: [(.openhat, "..x...x...x...x."), (.hat, "xxxxxxxxxxxxxxxx"), (.hat, ".xxx.xxx.xxx.xxx"), (.ride, "..x...x...x...x.")],
            percs: [[(.shaker, "xxxxxxxxxxxxxxxx")], [(.conga, "..x..x....x..x..")], [(.rim, "...x..x....x..x.")],
                    [(.cowbell, "...x.......x....")], [(.hat, "x.x.x.x.x.x.x.x."), (.openhat, "..x...x...x...x.")],
                    [(.tomhi, "......x.......x."), (.tommid, "...x...........x")], [(.snap, "...x.......x.x..")], [(.ride, "x.x.x.x.x.x.x.x.")]],
            bassRhythms: ["..x...x...x...x.", "x.^.x.^.x.^.x.^.", "..x..x....x..x..", "x--.x--.x--.x-o.",
                          ".x.x.x.x.x.x.x.x", "..x-..x-..x-..^-", "x..x..x...x..x..", "..xo..xo..xo..x^"],
            bassOctave: -24, bassLong: false,
            chordSounds: [.pad, .organ, .piano, .organ, .epiano, .epiano, .pluck, .strings],
            leadSounds: [.synth, .pluck, .piano, .synth, .organ, .pluck, .synth, .strings],
            textureSounds: [.pad, .pluck, .strings, .organ, .pad, .pluck, .strings, .pad],
            hits: [.kick, .clap, .snare, .hat, .openhat, .conga], halfTime: false),

        Genre(
            id: "lofi", name: "Lo-fi", bpm: 78, swing: 0.45, keyName: "C maj",
            scaleRoot: 60, scale: major,
            progression: [ch(53, Q.maj7, "Fmaj7"), ch(52, Q.min7, "Em7"), ch(50, Q.min9, "Dm9"), ch(48, Q.maj9, "Cmaj9")],
            kicks: ["x......x..x.....x.........x.....", "x.........x..x..x.......x.......",
                    "x..x......x.....x..x...x..x.....", "x.......x.x.....x.........x....."],
            snares: [(.rim, "....x.......x..."), (.snare, "....x.......x..o"), (.snap, "....x.......x...")],
            hats: [(.hat, "x.x.x.x.x.x.x.x."), (.shaker, "xoxoxoxoxoxoxoxo"), (.hat, "x.xox.x.x.xox.xo"), (.ride, "x...x...x...x...")],
            percs: [[(.shaker, "x.x.x.x.x.x.x.x.")], [(.conga, "x..x......x.x...")], [(.rim, "..x.....x.....x.")],
                    [(.snap, "....x.......x...")], [(.openhat, "......x.......x.")], [(.tomlo, "x.........x.....")],
                    [(.shaker, "xoxoxoxoxoxoxoxo"), (.conga, "...x.......x....")], [(.cowbell, "..x.......x.....")]],
            bassRhythms: ["x-------x---o---", "x-----x---x-----", "x---.---o---.---", "x--x----x--.o---",
                          "x---------x-----", "x-.-x-.-o-.-x-.-", "x-------^---o---", "x---x---o---x---"],
            bassOctave: -12, bassLong: false,
            chordSounds: [.epiano, .epiano, .epiano, .piano, .epiano, .epiano, .pluck, .strings],
            leadSounds: [.epiano, .pluck, .piano, .epiano, .strings, .pluck, .piano, .epiano],
            textureSounds: [.pad, .pluck, .strings, .organ, .pad, .pluck, .strings, .pad],
            hits: [.kick, .snare, .rim, .hat, .snap, .shaker], halfTime: false),

        Genre(
            id: "techno", name: "Techno", bpm: 130, swing: 0, keyName: "A min",
            scaleRoot: 57, scale: minor,
            progression: [ch(57, Q.min, "Am"), ch(57, Q.min, "Am"), ch(53, Q.maj, "F"), ch(55, Q.sus2, "Gsus2")],
            kicks: ["x...x...x...x...", "x...x...x...x...x...x...x...x.x.", "x...x...x...x..x", "x...x..xx...x..."],
            snares: [(.clap, "....x.......x..."), (.rim, "...x..x....x..x."), (.snare808, "....x.......x...")],
            hats: [(.openhat, "..x...x...x...x."), (.hat, "xxxxxxxxxxxxxxxx"), (.ride, "x.x.x.x.x.x.x.x."), (.hat, "x.xxx.xxx.xxx.xx")],
            percs: [[(.rim, "..x..x..x..x..x.")], [(.hat, "x.x.x.x.x.x.x.x.")], [(.tomlo, "...x.......x..x.")],
                    [(.shaker, "xxxxxxxxxxxxxxxx")], [(.cowbell, "..x..x....x..x..")], [(.ride, "..x...x...x...x.")],
                    [(.clap, "...x.......x....")], [(.tommid, "x..x..x..x..x...")]],
            bassRhythms: ["..x...x...x...x.", "xxxxxxxxxxxxxxxx", ".xx.xx.xxx.xx.x.", "x.x.x.x.x.x.x.x.",
                          "..xx..xx..xx..xx", "x..x..x..x..x..x", ".x.x.x.x.x.x.x.^", "x-..x-..x-..x-.."],
            bassOctave: -24, bassLong: false,
            chordSounds: [.pad, .synth, .synth, .organ, .synth, .pluck, .pluck, .pad],
            leadSounds: [.synth, .pluck, .synth, .pluck, .organ, .synth, .pluck, .synth],
            textureSounds: [.pad, .pluck, .strings, .pad, .pad, .pluck, .strings, .organ],
            hits: [.kick, .clap, .rim, .hat, .openhat, .tomlo], halfTime: false),

        Genre(
            id: "reggaeton", name: "Reggaeton", bpm: 96, swing: 0.05, keyName: "G min",
            scaleRoot: 55, scale: minor,
            progression: [ch(55, Q.min, "Gm"), ch(51, Q.maj, "Eb"), ch(58, Q.maj, "Bb"), ch(53, Q.maj, "F")],
            kicks: ["x...x...x...x...", "x...x...x...x..x", "x...x...x...x...x...x...x..x.x..", "x..xx...x..xx..."],
            snares: [(.snare, "...x..x....x..x."), (.rim, "...x..x....x..x."), (.clap, "...x..x....x..x.")],
            hats: [(.hat, "x.x.x.x.x.x.x.x."), (.shaker, "xxxxxxxxxxxxxxxx"), (.hat, "xxx.xxx.xxx.xxx."), (.openhat, "..x...x...x...x.")],
            percs: [[(.conga, "x..x..x.x..x..x.")], [(.cowbell, "x...x...x...x...")], [(.shaker, "x.xxx.xxx.xxx.xx")],
                    [(.tomhi, "......x.......x.")], [(.rim, "..x...x...x...x.")], [(.snap, "...x..x....x..x.")],
                    [(.conga, "..x..x....x..x.."), (.shaker, "x.x.x.x.x.x.x.x.")], [(.tomlo, "x......x..x.....")]],
            bassRhythms: ["x--x--x-x--x--x-", "x---x---x---x---", "x-----x---x-----", "x--x---.x--x---.",
                          "x-.x-.x.x-.x-.^.", "x-------x-------", "x--x--x---x-----", "x--o--x-x--o--^-"],
            bassOctave: -24, bassLong: false,
            chordSounds: [.pad, .pluck, .piano, .pluck, .epiano, .pluck, .pluck, .strings],
            leadSounds: [.pluck, .synth, .piano, .pluck, .strings, .synth, .pluck, .epiano],
            textureSounds: [.pad, .pluck, .strings, .pad, .pad, .pluck, .strings, .organ],
            hits: [.kick, .snare, .clap, .hat, .openhat, .conga], halfTime: false),
    ]
}
