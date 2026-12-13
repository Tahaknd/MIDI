import Foundation

// Gerçek zamanlı ses iş parçacığında çalışan küçük DSP yapı taşları.
// Kural: render sırasında bellek ayırma, kilit bekleme veya Objective-C çağrısı yok.

@inline(__always) public func midiToHz(_ note: Float) -> Float {
    440 * powf(2, (note - 69) / 12)
}

/// RBJ biquad filtre (transposed direct form II).
struct Biquad {
    enum Kind: UInt8 { case lowpass, highpass, bandpass }

    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var z1: Float = 0, z2: Float = 0

    mutating func set(_ kind: Kind, freq: Float, q: Float, sampleRate sr: Float) {
        let f = min(max(freq, 10), sr * 0.45)
        let w0 = 2 * Float.pi * f / sr
        let cw = cosf(w0), sw = sinf(w0)
        let alpha = sw / (2 * max(q, 0.05))
        let a0 = 1 + alpha
        var nb0: Float, nb1: Float, nb2: Float
        switch kind {
        case .lowpass:
            nb0 = (1 - cw) / 2; nb1 = 1 - cw; nb2 = (1 - cw) / 2
        case .highpass:
            nb0 = (1 + cw) / 2; nb1 = -(1 + cw); nb2 = (1 + cw) / 2
        case .bandpass:
            nb0 = alpha; nb1 = 0; nb2 = -alpha
        }
        b0 = nb0 / a0; b1 = nb1 / a0; b2 = nb2 / a0
        a1 = (-2 * cw) / a0; a2 = (1 - alpha) / a0
    }

    mutating func reset() { z1 = 0; z2 = 0 }

    @inline(__always) mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// Hızlı beyaz gürültü (xorshift32).
struct Noise {
    var state: UInt32
    init(seed: UInt32) { state = seed == 0 ? 0x9E3779B9 : seed }
    @inline(__always) mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return Float(Int32(bitPattern: state)) / Float(Int32.max)
    }
    /// 0...1 arası
    @inline(__always) mutating func unit() -> Float { next() * 0.5 + 0.5 }
}

enum Wave: Int32 { case sine = 0, triangle = 1, saw = 2, square = 3 }

@inline(__always) func polyBlep(_ t: Float, _ dt: Float) -> Float {
    if t < dt {
        let x = t / dt
        return x + x - x * x - 1
    }
    if t > 1 - dt {
        let x = (t - 1) / dt
        return x * x + x + x + 1
    }
    return 0
}

/// phase: 0..<1, dt: faz artışı (döngü/örnek). Testere ve kare dalgada polyBLEP ile örtüşme azaltılır.
@inline(__always) func oscillator(_ wave: Int32, phase t: Float, dt: Float) -> Float {
    switch wave {
    case 0: return sinf(2 * Float.pi * t)
    case 1: return 4 * abs(t - 0.5) - 1
    case 2: return (2 * t - 1) - polyBlep(t, dt)
    default:
        var s: Float = t < 0.5 ? 1 : -1
        s += polyBlep(t, dt)
        var t2 = t + 0.5
        if t2 >= 1 { t2 -= 1 }
        s -= polyBlep(t2, dt)
        return s
    }
}

/// time saniyede değerin 1/e'ye inmesi için örnek başına çarpan
@inline(__always) func expCoef(tau: Float, sampleRate: Float) -> Float {
    tau <= 0 ? 0 : expf(-1 / (tau * sampleRate))
}
