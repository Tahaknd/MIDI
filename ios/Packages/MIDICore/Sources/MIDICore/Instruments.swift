import Foundation

// MARK: - Dahili synth enstrümanları

public enum SynthPresetID: String, CaseIterable, Codable, Sendable {
    case piano, epiano, organ, synth, pad, bass, pluck, strings
}

struct Partial {
    var wave: Wave
    var mult: Float
    var gain: Float
    var detune: Float = 0  // cent
}

struct SynthPreset {
    var partials: [Partial]
    var attack: Float
    var decay: Float
    var sustain: Float
    var release: Float
    var cutoff: Float
    var q: Float = 0.707
    var filterEnv = false
}

enum SynthPresets {
    // Sıra SynthPresetID.allCases ile aynı. Ses motoru başlarken bir kez okunur.
    static let table: [SynthPreset] = SynthPresetID.allCases.map(make)

    static func make(_ id: SynthPresetID) -> SynthPreset {
        switch id {
        case .piano:
            return SynthPreset(partials: [Partial(wave: .triangle, mult: 1, gain: 0.55),
                                          Partial(wave: .sine, mult: 2, gain: 0.18),
                                          Partial(wave: .sine, mult: 3, gain: 0.06),
                                          Partial(wave: .sine, mult: 4.01, gain: 0.03)],
                               attack: 0.004, decay: 1.6, sustain: 0, release: 0.35, cutoff: 5000, filterEnv: true)
        case .epiano:
            return SynthPreset(partials: [Partial(wave: .sine, mult: 1, gain: 0.6),
                                          Partial(wave: .sine, mult: 4, gain: 0.12),
                                          Partial(wave: .sine, mult: 7, gain: 0.03)],
                               attack: 0.003, decay: 2.2, sustain: 0.15, release: 0.5, cutoff: 8000)
        case .organ:
            return SynthPreset(partials: [Partial(wave: .sine, mult: 0.5, gain: 0.25),
                                          Partial(wave: .sine, mult: 1, gain: 0.35),
                                          Partial(wave: .sine, mult: 2, gain: 0.2),
                                          Partial(wave: .sine, mult: 3, gain: 0.12),
                                          Partial(wave: .sine, mult: 4, gain: 0.07)],
                               attack: 0.01, decay: 0.1, sustain: 1, release: 0.08, cutoff: 9000)
        case .synth:
            return SynthPreset(partials: [Partial(wave: .saw, mult: 1, gain: 0.3, detune: -8),
                                          Partial(wave: .saw, mult: 1, gain: 0.3, detune: 8),
                                          Partial(wave: .square, mult: 0.5, gain: 0.12)],
                               attack: 0.01, decay: 0.4, sustain: 0.6, release: 0.25, cutoff: 2800, q: 2.5)
        case .pad:
            return SynthPreset(partials: [Partial(wave: .saw, mult: 1, gain: 0.22, detune: -12),
                                          Partial(wave: .saw, mult: 1, gain: 0.22, detune: 12),
                                          Partial(wave: .triangle, mult: 2, gain: 0.1)],
                               attack: 0.5, decay: 1.0, sustain: 0.8, release: 1.2, cutoff: 1600, q: 0.9)
        case .bass:
            return SynthPreset(partials: [Partial(wave: .square, mult: 1, gain: 0.3),
                                          Partial(wave: .sine, mult: 0.5, gain: 0.5)],
                               attack: 0.005, decay: 0.5, sustain: 0.5, release: 0.12, cutoff: 900, q: 3, filterEnv: true)
        case .pluck:
            return SynthPreset(partials: [Partial(wave: .saw, mult: 1, gain: 0.4),
                                          Partial(wave: .triangle, mult: 2, gain: 0.15)],
                               attack: 0.002, decay: 0.35, sustain: 0, release: 0.2, cutoff: 3500, q: 2, filterEnv: true)
        case .strings:
            return SynthPreset(partials: [Partial(wave: .saw, mult: 1, gain: 0.18, detune: -6),
                                          Partial(wave: .saw, mult: 1, gain: 0.18, detune: 6),
                                          Partial(wave: .saw, mult: 2, gain: 0.08, detune: 3)],
                               attack: 0.25, decay: 0.5, sustain: 0.85, release: 0.6, cutoff: 3000, q: 0.8)
        }
    }
}

// MARK: - Davul sesleri

public enum DrumID: String, CaseIterable, Codable, Sendable {
    case kick, kick808, snare, snare808, rim, clap, snap
    case hat, openhat, ride, crash
    case tomlo, tommid, tomhi, conga, shaker, cowbell

    /// General MIDI davul notası (harici cihazlara gönderilirken)
    public var gmNote: Int {
        switch self {
        case .kick: return 36
        case .kick808: return 35
        case .snare: return 38
        case .snare808: return 40
        case .rim: return 37
        case .clap, .snap: return 39
        case .hat: return 42
        case .openhat: return 46
        case .ride: return 51
        case .crash: return 49
        case .tomlo: return 45
        case .tommid: return 47
        case .tomhi: return 50
        case .conga: return 63
        case .shaker: return 70
        case .cowbell: return 56
        }
    }

    /// Birbirini susturan sesler (kapalı hi-hat açığı keser). -1 = yok
    public var chokeGroup: Int8 {
        switch self {
        case .hat, .openhat: return 0
        default: return -1
        }
    }

    /// Gelen General MIDI notasından davul sesi
    public static func fromGM(_ note: Int) -> DrumID? {
        switch note {
        case 35: return .kick808
        case 36: return .kick
        case 37: return .rim
        case 38: return .snare
        case 39: return .clap
        case 40: return .snare808
        case 41, 43, 45: return .tomlo
        case 47, 48: return .tommid
        case 50: return .tomhi
        case 42, 44: return .hat
        case 46: return .openhat
        case 49, 52, 55, 57: return .crash
        case 51, 53, 59: return .ride
        case 56: return .cowbell
        case 62, 63, 64: return .conga
        case 69, 70, 82: return .shaker
        default: return nil
        }
    }
}

/// Bir davul sesinin katmanı: ton (frekans kaymalı osilatör) ya da filtrelenmiş gürültü.
struct DrumLayer {
    var active = false
    var isNoise = false
    var wave: Int32 = 0
    var freq: Float = 0         // anlık frekans (ton)
    var freqRatio: Float = 1    // örnek başına frekans çarpanı (üstel kayma)
    var sweepLeft: Int = 0      // kaymanın kalan örnek sayısı
    var phase: Float = 0
    var level: Float = 0
    var peak: Float = 0
    var attackInc: Float = 0
    var attackLeft: Int = 0
    var decayCoef: Float = 0
    var delayLeft: Int = 0
    var filter = Biquad()
    var filtered = false
}

/// Davul tarifleri: web sürümündeki Web Audio tarifleriyle aynı. vel 0...1, hum ±%1.5 perde sapması.
struct DrumBuilder {
    let sr: Float
    let vel: Float
    let hum: Float
    let bright: Float
    /// Motorun önceden ayrılmış katman havuzundaki 4'lük dilim (bellek ayırma yok)
    let out: UnsafeMutablePointer<DrumLayer>
    private(set) var count = 0
    var maxLen: Float = 0.1
    static let maxLayers = 4

    init(sampleRate: Float, velocity: Float, hum: Float, out: UnsafeMutablePointer<DrumLayer>) {
        sr = sampleRate
        vel = velocity
        self.hum = hum
        bright = 0.6 + velocity * 0.6
        self.out = out
        for i in 0..<DrumBuilder.maxLayers { out[i].active = false }
    }

    private mutating func append(_ l: DrumLayer) {
        out[count] = l
        count += 1
    }

    private mutating func envelope(_ l: inout DrumLayer, peak: Float, decay: Float, attack: Float, delay: Float) {
        l.peak = peak
        l.delayLeft = Int(delay * sr)
        if attack > 0 {
            l.attackLeft = max(1, Int(attack * sr))
            l.attackInc = peak / Float(l.attackLeft)
            l.level = 0
        } else {
            l.level = peak
        }
        // Web Audio: exponentialRampToValueAtTime(0.0001, t + decay)
        l.decayCoef = powf(0.0001, 1 / max(1, decay * sr))
        maxLen = max(maxLen, delay + attack + decay)
    }

    mutating func tone(_ wave: Wave, _ f0: Float, _ f1: Float, decay: Float, peak: Float, sweep: Float = 0.6) {
        guard count < DrumBuilder.maxLayers else { return }
        var l = DrumLayer()
        l.active = true
        l.wave = wave.rawValue
        l.freq = f0 * hum
        if f1 > 0 {
            let n = max(1, Int(decay * sweep * sr))
            l.sweepLeft = n
            l.freqRatio = powf(f1 / f0, 1 / Float(n))
        }
        envelope(&l, peak: peak, decay: decay, attack: 0, delay: 0)
        append(l)
    }

    mutating func noise(_ decay: Float, _ kind: Biquad.Kind, _ freq: Float, q: Float = 0.707, peak: Float,
                        attack: Float = 0, delay: Float = 0) {
        guard count < DrumBuilder.maxLayers else { return }
        var l = DrumLayer()
        l.active = true
        l.isNoise = true
        l.filtered = true
        let f = kind == .lowpass ? freq * bright : freq
        l.filter.set(kind, freq: min(16000, f * hum), q: q, sampleRate: sr)
        envelope(&l, peak: peak, decay: decay, attack: attack, delay: delay)
        append(l)
    }

    mutating func click(_ freq: Float, _ peak: Float) {
        noise(0.012, .bandpass, freq, q: 1, peak: peak)
    }

    mutating func build(_ id: DrumID) {
        switch id {
        case .kick:
            tone(.sine, 150, 45, decay: 0.45, peak: 1.0, sweep: 0.35)
            tone(.triangle, 380, 60, decay: 0.035, peak: 0.5)
            click(3000 * bright, 0.25)
        case .kick808:
            tone(.sine, 120, 42, decay: 1.4, peak: 1.0, sweep: 0.15)
            click(1800, 0.2)
        case .snare:
            tone(.triangle, 210, 170, decay: 0.11, peak: 0.55)
            tone(.sine, 340, 300, decay: 0.06, peak: 0.25)
            noise(0.2 + vel * 0.08, .highpass, 1400, peak: 0.65)
            noise(0.12, .bandpass, 4500, q: 0.8, peak: 0.25)
        case .snare808:
            tone(.triangle, 185, 0, decay: 0.18, peak: 0.45)
            tone(.triangle, 330, 0, decay: 0.12, peak: 0.25)
            noise(0.25, .highpass, 2200, peak: 0.5)
        case .rim:
            tone(.square, 830, 0, decay: 0.025, peak: 0.25)
            tone(.triangle, 1700, 0, decay: 0.02, peak: 0.2)
            click(3500, 0.4)
        case .clap:
            noise(0.025, .bandpass, 1150, q: 1.4, peak: 0.75)
            noise(0.025, .bandpass, 1250, q: 1.4, peak: 0.75, delay: 0.011)
            noise(0.025, .bandpass, 1100, q: 1.4, peak: 0.75, delay: 0.022)
            noise(0.22, .bandpass, 1200, q: 1.4, peak: 0.75, delay: 0.031)
        case .snap:
            noise(0.04, .bandpass, 2600, q: 3, peak: 0.9)
            noise(0.08, .highpass, 5000, peak: 0.2)
        case .hat:
            noise(0.045 + vel * 0.03, .highpass, 7500, peak: 0.45)
            noise(0.03, .bandpass, 10000, q: 1, peak: 0.2)
        case .openhat:
            noise(0.55, .highpass, 7000, peak: 0.38)
            noise(0.4, .bandpass, 9500, q: 1, peak: 0.18)
        case .ride:
            noise(1.6, .bandpass, 6500, q: 1.5, peak: 0.22)
            tone(.square, 2550, 0, decay: 0.9, peak: 0.025)
            tone(.square, 3700, 0, decay: 0.6, peak: 0.02)
            click(5000, 0.2)
        case .crash:
            noise(1.8, .highpass, 4200, peak: 0.42)
            noise(1.0, .bandpass, 8500, q: 0.8, peak: 0.2)
            click(4000, 0.3)
        case .tomlo:
            tone(.sine, 125, 85, decay: 0.5, peak: 0.85)
            click(2000, 0.15)
        case .tommid:
            tone(.sine, 170, 115, decay: 0.42, peak: 0.8)
            click(2400, 0.15)
        case .tomhi:
            tone(.sine, 230, 160, decay: 0.35, peak: 0.75)
            click(2800, 0.15)
        case .conga:
            tone(.sine, 360, 320, decay: 0.22, peak: 0.7, sweep: 0.8)
            tone(.sine, 720, 0, decay: 0.03, peak: 0.15)
            click(2500, 0.25)
        case .shaker:
            noise(0.09, .bandpass, 6500, q: 1.2, peak: 0.35, attack: 0.025)
        case .cowbell:
            tone(.square, 545, 0, decay: 0.35, peak: 0.13)
            tone(.square, 815, 0, decay: 0.35, peak: 0.13)
            click(3000, 0.1)
        }
    }
}
