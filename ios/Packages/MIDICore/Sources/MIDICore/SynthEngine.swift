import Foundation

/// Kullanıcı sesinin bellekteki hali (mono, Float32). Ses motoru bu belleği kopyalamadan okur.
/// Önemli: bir SampleData, çalınıyor olabileceği sürece serbest bırakılmamalıdır
/// (uygulama silinen sesleri oturum sonuna kadar saklar).
public final class SampleData: @unchecked Sendable {
    public let frames: Int
    public let sampleRate: Double
    let pointer: UnsafeMutablePointer<Float>

    public init(samples: [Float], sampleRate: Double) {
        frames = samples.count
        self.sampleRate = sampleRate
        pointer = .allocate(capacity: max(1, samples.count))
        samples.withUnsafeBufferPointer { src in
            if let base = src.baseAddress { pointer.initialize(from: base, count: samples.count) }
        }
    }

    public var duration: Double { Double(frames) / sampleRate }

    public subscript(i: Int) -> Float { pointer[i] }

    /// Ters çevrilmiş kopya
    public func reversed() -> SampleData {
        SampleData(samples: (0..<frames).reversed().map { pointer[$0] }, sampleRate: sampleRate)
    }

    deinit { pointer.deallocate() }
}

/// Ses motoruna ne çalınacağı
public enum EngineInstrument {
    case synth(SynthPresetID)
    case drum(DrumID)
    case sample(SamplePlayback)
}

public struct SamplePlayback {
    public var data: SampleData
    public var rootNote: Int
    public var loop: Bool
    public var trimSeconds: Double
    public var oneShot: Bool
    /// Örneğin bittiği yer (saniye); nil = dosyanın sonu
    public var endSeconds: Double?

    public init(data: SampleData, rootNote: Int, loop: Bool = false, trimSeconds: Double = 0, oneShot: Bool = false,
                endSeconds: Double? = nil) {
        self.data = data
        self.rootNote = rootNote
        self.loop = loop
        self.trimSeconds = trimSeconds
        self.oneShot = oneShot
        self.endSeconds = endSeconds
    }
}

// MARK: - Olaylar (arayüz → ses iş parçacığı)

struct EngineEvent {
    enum Kind: UInt8 { case noteOn, noteOff, allOff, bend, mod, volume }
    var kind: Kind = .noteOn
    var key: Int32 = 0
    var note: Float = 60
    var value: Float = 0      // velocity / bend / mod / volume
    var instrument: UInt8 = 0 // 0 synth, 1 drum, 2 sample
    var preset: Int32 = 0
    var data: UnsafePointer<Float>?
    var frames: Int = 0
    var srcRate: Double = 44100
    var root: Float = 60
    var loop = false
    var oneShot = false
    var trimFrames: Int = 0
    var repeatSamples: Int = 0
}

// MARK: - Ses (voice)

struct Voice {
    enum Kind: UInt8 { case synth, sample, drum }
    enum Stage: UInt8 { case attack, decay, release }

    var active = false
    var key: Int32 = 0
    var age: UInt32 = 0
    var kind: Kind = .synth
    var choke: Int8 = -1

    // genlik zarfı
    var stage: Stage = .attack
    var env: Float = 0
    var peak: Float = 0
    var attackInc: Float = 0
    var sustainLevel: Float = 0
    var decayCoef: Float = 0
    var releaseCoef: Float = 0

    // synth
    var partialCount = 0
    var phase = SIMD8<Float>(repeating: 0)
    var baseInc = SIMD8<Float>(repeating: 0)  // döngü/örnek, pitch bend hariç
    var gains = SIMD8<Float>(repeating: 0)
    var waves = SIMD8<Int32>(repeating: 0)
    var filter = Biquad()
    var cutoff: Float = 8000
    var q: Float = 0.707
    var filterEnv = false
    var filterEnvLevel: Float = 1
    var filterEnvCoef: Float = 1
    var counter = 0

    // örnek (sample)
    var data: UnsafePointer<Float>?
    var frames = 0
    var pos: Double = 0
    var rate: Double = 1
    var loop = false
    var loopStart: Double = 0
    var oneShot = false

    // davul
    var drumSamplesLeft = 0
    var chokeLevel: Float = 1
    var choking = false
    var noise = Noise(seed: 1)
}

/// Polifonik ses motoru. `render` gerçek zamanlı ses iş parçacığından çağrılır;
/// diğer tüm metotlar herhangi bir iş parçacığından güvenle çağrılabilir.
public final class SynthEngine: @unchecked Sendable {
    public let sampleRate: Double
    let sr: Float
    let maxVoices: Int
    static let drumLayerCount = DrumBuilder.maxLayers

    private let voices: UnsafeMutablePointer<Voice>
    private let layers: UnsafeMutablePointer<DrumLayer>
    private var ageCounter: UInt32 = 0
    private var rng = Noise(seed: 0xC0FFEE)
    private let presets = SynthPresets.table
    private let drumTable = DrumID.allCases  // önbellek: allCases her çağrıda dizi oluşturur

    // olay kuyruğu (üretici: arayüz, tüketici: ses iş parçacığı)
    private let lock = NSLock()
    private let queueCapacity = 1024
    private let queue: UnsafeMutablePointer<EngineEvent>
    private var queueCount = 0

    // note repeat tablosu (yalnızca ses iş parçacığı)
    private struct Repeater { var active = false; var event = EngineEvent(); var countdown = 0 }
    private let repeaterCapacity = 32
    private let repeaters: UnsafeMutablePointer<Repeater>

    // global durum (yalnızca ses iş parçacığı)
    private var bendTarget: Float = 0, bend: Float = 0     // cent
    private var modTarget: Float = 0, mod: Float = 0       // 0...1
    private var volTarget: Float = 0.8, vol: Float = 0.8
    private var lfoPhase: Float = 0
    public var bendRangeCents: Float = 200
    /// Tempoya senkron loop çalar (soundpad, ritimler)
    public let sequencer = Sequencer()

    public init(sampleRate: Double, maxVoices: Int = 96) {
        self.sampleRate = sampleRate
        sr = Float(sampleRate)
        self.maxVoices = maxVoices
        voices = .allocate(capacity: maxVoices)
        voices.initialize(repeating: Voice(), count: maxVoices)
        layers = .allocate(capacity: maxVoices * SynthEngine.drumLayerCount)
        layers.initialize(repeating: DrumLayer(), count: maxVoices * SynthEngine.drumLayerCount)
        repeaters = .allocate(capacity: repeaterCapacity)
        repeaters.initialize(repeating: Repeater(), count: repeaterCapacity)
        queue = .allocate(capacity: queueCapacity)
        queue.initialize(repeating: EngineEvent(), count: queueCapacity)
        for i in 0..<maxVoices { voices[i].noise = Noise(seed: UInt32(i * 7919 + 17)) }
    }

    deinit {
        voices.deinitialize(count: maxVoices); voices.deallocate()
        layers.deinitialize(count: maxVoices * SynthEngine.drumLayerCount); layers.deallocate()
        queue.deinitialize(count: queueCapacity); queue.deallocate()
        repeaters.deinitialize(count: repeaterCapacity); repeaters.deallocate()
    }

    // MARK: Genel API

    /// repeatEvery > 0: nota bırakılana kadar bu aralıkla (saniye) örnek hassasiyetinde yeniden çalınır (note repeat)
    public func noteOn(key: Int32, note: Int, velocity: Float, instrument: EngineInstrument, repeatEvery: Double = 0) {
        var e = EngineEvent()
        e.repeatSamples = repeatEvery > 0 ? max(64, Int(repeatEvery * sampleRate)) : 0
        e.kind = .noteOn
        e.key = key
        e.note = Float(note)
        e.value = min(max(velocity, 0), 1)
        switch instrument {
        case .synth(let p):
            e.instrument = 0
            e.preset = Int32(SynthPresetID.allCases.firstIndex(of: p) ?? 0)
        case .drum(let d):
            e.instrument = 1
            e.preset = Int32(DrumID.allCases.firstIndex(of: d) ?? 0)
        case .sample(let s):
            e.instrument = 2
            e.data = UnsafePointer(s.data.pointer)
            e.frames = SynthEngine.endFrame(s.data, s.endSeconds)
            e.srcRate = s.data.sampleRate
            e.root = Float(s.rootNote)
            e.loop = s.loop
            e.oneShot = s.oneShot
            e.trimFrames = min(s.data.frames - 1, max(0, Int(s.trimSeconds * s.data.sampleRate)))
        }
        push(e)
    }

    public func noteOff(key: Int32) {
        var e = EngineEvent(); e.kind = .noteOff; e.key = key; push(e)
    }

    public func allNotesOff() {
        var e = EngineEvent(); e.kind = .allOff; push(e)
    }

    /// -1...1
    public func setPitchBend(_ v: Float) {
        var e = EngineEvent(); e.kind = .bend; e.value = min(max(v, -1), 1); push(e)
    }

    /// 0...1 (vibrato derinliği)
    public func setModulation(_ v: Float) {
        var e = EngineEvent(); e.kind = .mod; e.value = min(max(v, 0), 1); push(e)
    }

    public func setVolume(_ v: Float) {
        var e = EngineEvent(); e.kind = .volume; e.value = min(max(v, 0), 1); push(e)
    }

    private func push(_ e: EngineEvent) {
        lock.lock()
        if queueCount < queueCapacity {
            queue[queueCount] = e
            queueCount += 1
        }
        lock.unlock()
    }

    static func endFrame(_ d: SampleData, _ end: Double?) -> Int {
        guard let end else { return d.frames }
        return min(d.frames, max(2, Int(end * d.sampleRate)))
    }

    /// Çalan ses sayısı (yaklaşık, test/hata ayıklama için)
    public var activeVoiceCount: Int {
        var n = 0
        for i in 0..<maxVoices where voices[i].active { n += 1 }
        return n
    }

    // MARK: Render

    /// Gerçek zamanlı: kilidi beklemez (meşgulse olaylar bir sonraki bloğa kalır).
    public func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>?) {
        if lock.try() {
            for i in 0..<queueCount { handle(queue[i]) }
            queueCount = 0
            lock.unlock()
        }

        for i in 0..<frames { left[i] = 0 }

        var start = 0
        let block = 32
        while start < frames {
            let n = min(block, frames - start)
            // blok başına global parametre yumuşatma
            bend += (bendTarget - bend) * 0.25
            mod += (modTarget - mod) * 0.2
            lfoPhase += 5.5 * Float(n) / sr
            if lfoPhase >= 1 { lfoPhase -= 1 }
            let vibCents = mod * 35 * sinf(2 * Float.pi * lfoPhase)
            let pitchMul = powf(2, (bend + vibCents) / 1200)
            sequencer.process(frames: n, sampleRate: sampleRate,
                              start: { self.startVoice($0) },
                              stop: { key in
                                  for i in 0..<self.maxVoices where self.voices[i].active && self.voices[i].key == key { self.release(i) }
                              })
            for r in 0..<repeaterCapacity where repeaters[r].active {
                repeaters[r].countdown -= n
                if repeaters[r].countdown <= 0 {
                    repeaters[r].countdown += repeaters[r].event.repeatSamples
                    startVoice(repeaters[r].event)
                }
            }
            let out = left + start
            for v in 0..<maxVoices where voices[v].active {
                switch voices[v].kind {
                case .synth: renderSynth(v, out, n, pitchMul)
                case .sample: renderSample(v, out, n, pitchMul)
                case .drum: renderDrum(v, out, n)
                }
            }
            start += n
        }

        // ses seviyesi + yumuşak kırpma (sert distorsiyonu önler)
        for i in 0..<frames {
            vol += (volTarget - vol) * 0.002
            let x = left[i] * vol * 1.4
            left[i] = tanhf(x)
        }
        if let right = right {
            for i in 0..<frames { right[i] = left[i] }
        }
    }

    // MARK: Olay işleme (ses iş parçacığı)

    private func handle(_ e: EngineEvent) {
        switch e.kind {
        case .noteOn:
            startVoice(e)
            if e.repeatSamples > 0 {
                for r in 0..<repeaterCapacity where !repeaters[r].active {
                    repeaters[r] = Repeater(active: true, event: e, countdown: e.repeatSamples)
                    break
                }
            }
        case .noteOff:
            for r in 0..<repeaterCapacity where repeaters[r].active && repeaters[r].event.key == e.key { repeaters[r].active = false }
            for i in 0..<maxVoices where voices[i].active && voices[i].key == e.key { release(i) }
        case .allOff:
            for r in 0..<repeaterCapacity { repeaters[r].active = false }
            for i in 0..<maxVoices where voices[i].active { release(i) }
        case .bend: bendTarget = e.value * bendRangeCents
        case .mod: modTarget = e.value
        case .volume: volTarget = e.value
        }
    }

    private func release(_ i: Int) {
        switch voices[i].kind {
        case .drum: break // davullar sonuna kadar çalar
        case .sample where voices[i].oneShot: break
        default: voices[i].stage = .release
        }
    }

    private func allocateVoice() -> Int {
        var oldest = 0
        var oldestAge = UInt32.max
        var releasingOldest = -1
        var releasingAge = UInt32.max
        for i in 0..<maxVoices {
            if !voices[i].active { return i }
            if voices[i].stage == .release && voices[i].age < releasingAge { releasingAge = voices[i].age; releasingOldest = i }
            if voices[i].age < oldestAge { oldestAge = voices[i].age; oldest = i }
        }
        return releasingOldest >= 0 ? releasingOldest : oldest
    }

    private func startVoice(_ e: EngineEvent) {
        // aynı anahtarla çalan önceki sesi bırak (yeniden tetikleme)
        for i in 0..<maxVoices where voices[i].active && voices[i].key == e.key { release(i) }

        if e.instrument == 1 {
            let drum = drumTable[Int(e.preset)]
            let g = drum.chokeGroup
            if g >= 0 {
                for i in 0..<maxVoices where voices[i].active && voices[i].choke == g { voices[i].choking = true }
            }
        }

        let idx = allocateVoice()
        ageCounter &+= 1
        let noiseState = voices[idx].noise
        var v = Voice()
        v.noise = noiseState
        v.active = true
        v.key = e.key
        v.age = ageCounter
        let vel = e.value

        switch e.instrument {
        case 0:
            let p = presets[Int(e.preset)]
            v.kind = .synth
            let f = midiToHz(e.note)
            v.partialCount = min(8, p.partials.count)
            for k in 0..<v.partialCount {
                let pa = p.partials[k]
                v.baseInc[k] = f * pa.mult * powf(2, pa.detune / 1200) / sr
                v.gains[k] = pa.gain
                v.waves[k] = pa.wave.rawValue
                v.phase[k] = rng.unit()  // serbest faz: daha doğal
            }
            v.peak = 0.35 * (0.25 + vel * 0.75)
            v.attackInc = v.peak / max(1, p.attack * sr)
            v.sustainLevel = v.peak * p.sustain
            v.decayCoef = expCoef(tau: p.decay / 3, sampleRate: sr)
            v.releaseCoef = expCoef(tau: p.release / 4, sampleRate: sr)
            v.cutoff = min(18000, p.cutoff * (0.6 + vel * 0.6))
            v.q = p.q
            v.filterEnv = p.filterEnv
            v.filterEnvLevel = 1
            v.filterEnvCoef = expCoef(tau: p.decay / 2, sampleRate: sr)
            v.filter.set(.lowpass, freq: v.cutoff, q: v.q, sampleRate: sr)
        case 2:
            v.kind = .sample
            v.data = e.data
            v.frames = e.frames
            v.pos = Double(e.trimFrames)
            v.loopStart = Double(e.trimFrames)
            v.loop = e.loop
            v.oneShot = e.oneShot
            v.rate = (e.srcRate / sampleRate) * pow(2, Double(e.note - e.root) / 12)
            v.peak = 0.9 * (0.2 + vel * 0.8)
            v.attackInc = v.peak / max(1, 0.003 * sr)
            v.sustainLevel = v.peak
            v.decayCoef = 1
            v.releaseCoef = expCoef(tau: 0.03, sampleRate: sr)
        default:
            v.kind = .drum
            let drum = drumTable[Int(e.preset)]
            v.choke = drum.chokeGroup
            let vMul = (0.25 + vel * 0.75) * (0.94 + rng.unit() * 0.12)
            let hum = 1 + (rng.unit() - 0.5) * 0.03
            var b = DrumBuilder(sampleRate: sr, velocity: vel, hum: hum, out: layers + idx * SynthEngine.drumLayerCount)
            b.build(drum)
            for k in 0..<b.count { b.out[k].peak *= vMul; b.out[k].level *= vMul; b.out[k].attackInc *= vMul }
            v.drumSamplesLeft = Int((b.maxLen + 0.05) * sr)
            v.peak = 1
        }
        voices[idx] = v
    }

    // MARK: Ses render'ları

    @inline(__always) private func advanceEnvelope(_ v: inout Voice) -> Bool {
        switch v.stage {
        case .attack:
            v.env += v.attackInc
            if v.env >= v.peak { v.env = v.peak; v.stage = .decay }
        case .decay:
            v.env = v.sustainLevel + (v.env - v.sustainLevel) * v.decayCoef
            if v.sustainLevel == 0 && v.env < 0.0002 { return false }
        case .release:
            v.env *= v.releaseCoef
            if v.env < 0.0002 { return false }
        }
        return true
    }

    private func renderSynth(_ idx: Int, _ out: UnsafeMutablePointer<Float>, _ n: Int, _ pitchMul: Float) {
        var v = voices[idx]
        let inc = v.baseInc * pitchMul
        let count = v.partialCount
        for i in 0..<n {
            if v.counter & 31 == 0 && v.filterEnv {
                let c = v.cutoff * (0.25 + 0.75 * v.filterEnvLevel)
                v.filter.set(.lowpass, freq: c, q: v.q, sampleRate: sr)
            }
            v.counter &+= 1
            if v.filterEnv { v.filterEnvLevel *= v.filterEnvCoef }

            var s: Float = 0
            for k in 0..<count {
                var ph = v.phase[k]
                s += oscillator(v.waves[k], phase: ph, dt: inc[k]) * v.gains[k]
                ph += inc[k]
                if ph >= 1 { ph -= floorf(ph) }
                v.phase[k] = ph
            }
            if !advanceEnvelope(&v) { v.active = false; break }
            out[i] += v.filter.process(s) * v.env
        }
        voices[idx] = v
    }

    private func renderSample(_ idx: Int, _ out: UnsafeMutablePointer<Float>, _ n: Int, _ pitchMul: Float) {
        var v = voices[idx]
        guard let data = v.data, v.frames > 1 else { voices[idx].active = false; return }
        let rate = v.rate * Double(pitchMul)
        let last = Double(v.frames - 1)
        for i in 0..<n {
            if v.pos >= last {
                if v.loop && last - v.loopStart > 1 { v.pos = v.loopStart + (v.pos - last) }
                else { v.active = false; break }
            }
            let i0 = Int(v.pos)
            let frac = Float(v.pos - Double(i0))
            let s = data[i0] + (data[i0 + 1] - data[i0]) * frac
            if !advanceEnvelope(&v) { v.active = false; break }
            out[i] += s * v.env
            v.pos += rate
        }
        voices[idx] = v
    }

    private func renderDrum(_ idx: Int, _ out: UnsafeMutablePointer<Float>, _ n: Int) {
        var v = voices[idx]
        let ls = layers + idx * SynthEngine.drumLayerCount
        let chokeCoef = expCoef(tau: 0.015, sampleRate: sr)
        for i in 0..<n {
            var s: Float = 0
            for k in 0..<SynthEngine.drumLayerCount where ls[k].active {
                if ls[k].delayLeft > 0 { ls[k].delayLeft -= 1; continue }
                let x: Float
                if ls[k].isNoise {
                    x = ls[k].filter.process(v.noise.next())
                } else {
                    let dt = ls[k].freq / sr
                    x = oscillator(ls[k].wave, phase: ls[k].phase, dt: dt)
                    ls[k].phase += dt
                    if ls[k].phase >= 1 { ls[k].phase -= floorf(ls[k].phase) }
                    if ls[k].sweepLeft > 0 { ls[k].freq *= ls[k].freqRatio; ls[k].sweepLeft -= 1 }
                }
                s += x * ls[k].level
                if ls[k].attackLeft > 0 {
                    ls[k].level += ls[k].attackInc
                    ls[k].attackLeft -= 1
                } else {
                    ls[k].level *= ls[k].decayCoef
                }
            }
            if v.choking {
                v.chokeLevel *= chokeCoef
                if v.chokeLevel < 0.0002 { v.active = false; break }
            }
            out[i] += s * v.chokeLevel
            v.drumSamplesLeft -= 1
            if v.drumSamplesLeft <= 0 { v.active = false; break }
        }
        voices[idx] = v
    }
}
