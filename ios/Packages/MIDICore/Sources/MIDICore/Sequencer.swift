import Foundation

/// Bir loop içindeki tek nota. `step` 16'lık nota cinsindendir.
/// Kullanıcı sesi (örnek) referansı: kimliğe göre karşılaştırılır
public struct SampleRef: Hashable, @unchecked Sendable {
    public let data: SampleData
    public let trimSeconds: Double
    public let endSeconds: Double?
    /// Perde kaydırma (yarım ses)
    public let pitch: Int
    public init(data: SampleData, trimSeconds: Double = 0, endSeconds: Double? = nil, pitch: Int = 0) {
        self.data = data
        self.trimSeconds = trimSeconds
        self.endSeconds = endSeconds
        self.pitch = pitch
    }
    public static func == (a: SampleRef, b: SampleRef) -> Bool {
        a.data === b.data && a.trimSeconds == b.trimSeconds && a.endSeconds == b.endSeconds && a.pitch == b.pitch
    }
    public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(data)); h.combine(trimSeconds) }
}

public struct SeqNote: Hashable, Sendable {
    public enum Sound: Hashable, Sendable {
        case synth(SynthPresetID)
        case drum(DrumID)
        case sample(SampleRef)     // orijinal perdesinde çalar (note = kök)
    }
    public var step: Int
    public var length: Double      // 16'lık cinsinden süre (davullarda yok sayılır)
    public var note: Int
    public var velocity: Float
    public var sound: Sound

    public init(step: Int, length: Double = 1, note: Int = 60, velocity: Float = 0.9, sound: Sound) {
        self.step = step
        self.length = length
        self.note = note
        self.velocity = velocity
        self.sound = sound
    }
}

/// Tempoya senkron çalan loop. Uzunluk 16'lık cinsinden (16 = 1 ölçü).
public struct SeqLoop: Hashable, Sendable {
    public var steps: Int
    public var notes: [SeqNote]

    public init(steps: Int, notes: [SeqNote]) {
        self.steps = max(1, steps)
        self.notes = notes
    }
}

/// Örnek hassasiyetinde loop çalar (Launchpad / soundpad gibi).
/// - Her iz (track) aynı anda tek loop çalar; yeni loop bir sonraki ölçü başında devreye girer.
/// - Loop'lar global ölçüye hizalıdır: akor yürüyüşleri izler arasında hep uyumlu kalır.
/// Arayüz metotları herhangi bir iş parçacığından çağrılabilir; `process` yalnızca ses iş parçacığındandır.
public final class Sequencer: @unchecked Sendable {
    /// 8 sütun izi + 1 looper izi
    public static let trackCount = 9
    public static let looperTrack = 8

    private let lock = NSLock()

    // arayüz → ses iş parçacığı (kilitli)
    private var pendingLoops: [SeqLoop?] = Array(repeating: nil, count: trackCount)
    private var pendingSet: [Bool] = Array(repeating: false, count: trackCount)
    private var pendingBPM: Double = 120
    private var pendingSwing: Double = 0
    private var pendingMetronome = false
    private var pendingStopAll = false
    private var pendingGain: [Float] = Array(repeating: 1, count: trackCount)
    private var pendingMute: [Bool] = Array(repeating: false, count: trackCount)
    private var dirty = true

    // ses iş parçacığı durumu
    private var loops: [SeqLoop?] = Array(repeating: nil, count: trackCount)
    private var queued: [SeqLoop?] = Array(repeating: nil, count: trackCount)
    private var queuedSet: [Bool] = Array(repeating: false, count: trackCount)
    private var bpm: Double = 120
    private var swing: Double = 0
    private var metronome = false
    private var gain: [Float] = Array(repeating: 1, count: trackCount)
    private var mute: [Bool] = Array(repeating: false, count: trackCount)
    private var running = false
    private var stepCounter = 0          // çalınmış 16'lık sayısı (bir sonraki çalınacak adım)
    private var samplesToNextStep: Double = 0
    private var keyCounter: Int32 = 0
    private var lastSPS: Double = 0

    private struct Scheduled {
        var countdown: Int
        var on: Bool
        var key: Int32
        var note: SeqNote
    }
    private var scheduled: [Scheduled] = []

    // arayüzün okuduğu durum (kilit altında kopyalanır)
    public struct Snapshot: Equatable, Sendable {
        public var playing: [Bool] = Array(repeating: false, count: Sequencer.trackCount)
        public var queuedOn: [Bool] = Array(repeating: false, count: Sequencer.trackCount)
        public var queuedOff: [Bool] = Array(repeating: false, count: Sequencer.trackCount)
        public var step = 0
        /// 16'lık cinsinden kesirli konum (kayıt için)
        public var position: Double = 0
        public var running = false
    }
    private var snapshot = Snapshot()

    public init() {
        scheduled.reserveCapacity(512)
    }

    // MARK: Arayüz API

    public func setTempo(bpm: Double, swing: Double = 0) {
        lock.lock()
        pendingBPM = min(max(bpm, 40), 240)
        pendingSwing = min(max(swing, 0), 0.75)
        dirty = true
        lock.unlock()
    }

    public func setMetronome(_ on: Bool) {
        lock.lock(); pendingMetronome = on; dirty = true; lock.unlock()
    }

    /// Bir sonraki ölçü başında `track` izinde `loop` çalmaya başlar; nil ise iz durur.
    public func launch(track: Int, loop: SeqLoop?) {
        guard (0..<Sequencer.trackCount).contains(track) else { return }
        lock.lock()
        pendingLoops[track] = loop
        pendingSet[track] = true
        dirty = true
        lock.unlock()
    }

    /// İz ses seviyesi (0...1) ve sessize alma; bir sonraki notadan itibaren geçerli
    public func setMix(track: Int, gain g: Float, muted: Bool) {
        guard (0..<Sequencer.trackCount).contains(track) else { return }
        lock.lock()
        pendingGain[track] = min(max(g, 0), 1)
        pendingMute[track] = muted
        dirty = true
        lock.unlock()
    }

    public func stopAll() {
        lock.lock()
        pendingStopAll = true
        for i in 0..<Sequencer.trackCount { pendingSet[i] = false; pendingLoops[i] = nil }
        dirty = true
        lock.unlock()
    }

    public var state: Snapshot {
        lock.lock(); defer { lock.unlock() }
        return snapshot
    }

    // MARK: Ses iş parçacığı

    /// `frames` örneklik blok için olayları üretir. Gerçek zamanlı: kilidi beklemez.
    func process(frames: Int, sampleRate: Double, start: (EngineEvent) -> Void, stop: (Int32) -> Void) {
        if lock.try() {
            if dirty {
                bpm = pendingBPM
                swing = pendingSwing
                metronome = pendingMetronome
                gain = pendingGain
                mute = pendingMute
                if pendingStopAll {
                    pendingStopAll = false
                    for i in 0..<Sequencer.trackCount { loops[i] = nil; queued[i] = nil; queuedSet[i] = false }
                    for s in scheduled where !s.on { stop(s.key) }
                    scheduled.removeAll(keepingCapacity: true)
                    running = false
                }
                for i in 0..<Sequencer.trackCount where pendingSet[i] {
                    pendingSet[i] = false
                    queued[i] = pendingLoops[i]
                    queuedSet[i] = true
                    pendingLoops[i] = nil
                }
                dirty = false
            }
            lock.unlock()
        }

        if !running {
            // ilk loop: hemen başla
            if (queuedSet.contains(where: { $0 }) && queued.contains(where: { $0 != nil })) || metronome {
                running = true
                stepCounter = 0
                samplesToNextStep = 0
            } else {
                for i in 0..<Sequencer.trackCount where queuedSet[i] { queuedSet[i] = false; queued[i] = nil }
                runScheduled(frames: frames, start: start, stop: stop)
                publish()
                return
            }
        }

        let sps = sampleRate * 60 / bpm / 4
        lastSPS = sps
        var offset = 0
        while true {
            let wait = Int(samplesToNextStep.rounded(.up))
            if offset + wait >= frames {
                samplesToNextStep -= Double(frames - offset)
                break
            }
            offset += max(0, wait)
            samplesToNextStep += sps
            fireStep(offset: offset, sps: sps)
            if !running { break }
        }

        runScheduled(frames: frames, start: start, stop: stop)
        publish()
    }

    private func fireStep(offset: Int, sps: Double) {
        let step = stepCounter
        stepCounter += 1
        if step % 16 == 0 {
            for i in 0..<Sequencer.trackCount where queuedSet[i] {
                loops[i] = queued[i]
                queued[i] = nil
                queuedSet[i] = false
            }
            if !loops.contains(where: { $0 != nil }) && !metronome {
                running = false
                return
            }
        }
        // swing: tek numaralı 16'lıklar geciktirilir
        let swingDelay = step % 2 == 1 ? Int(swing * sps * 0.5) : 0
        for t in 0..<Sequencer.trackCount {
            guard let loop = loops[t], !mute[t] else { continue }
            let local = step % loop.steps
            for var n in loop.notes where n.step == local {
                n.velocity *= gain[t]
                keyCounter = keyCounter &+ 1
                let key = -2_000_000 - (keyCounter & 0xFFFFF)
                scheduled.append(Scheduled(countdown: offset + swingDelay, on: true, key: key, note: n))
                if n.sound.needsRelease {
                    let len = max(1, Int(n.length * sps * 0.95))
                    scheduled.append(Scheduled(countdown: offset + swingDelay + len, on: false, key: key, note: n))
                }
            }
        }
        if metronome && step % 4 == 0 {
            keyCounter = keyCounter &+ 1
            let accent = step % 16 == 0
            let click = SeqNote(step: 0, note: 0, velocity: accent ? 0.75 : 0.45, sound: .drum(accent ? .cowbell : .rim))
            scheduled.append(Scheduled(countdown: offset, on: true, key: -3_000_000 - (keyCounter & 0xFFFF), note: click))
        }
    }

    private func runScheduled(frames: Int, start: (EngineEvent) -> Void, stop: (Int32) -> Void) {
        var i = 0
        while i < scheduled.count {
            if scheduled[i].countdown < frames {
                let s = scheduled[i]
                if s.on { start(Sequencer.event(s.note, key: s.key)) } else { stop(s.key) }
                scheduled.swapAt(i, scheduled.count - 1)
                scheduled.removeLast()
            } else {
                scheduled[i].countdown -= frames
                i += 1
            }
        }
    }

    private func publish() {
        guard lock.try() else { return }
        for i in 0..<Sequencer.trackCount {
            snapshot.playing[i] = loops[i] != nil
            let q = queuedSet[i] || pendingSet[i]
            let target = pendingSet[i] ? pendingLoops[i] : queued[i]
            snapshot.queuedOn[i] = q && target != nil
            snapshot.queuedOff[i] = q && target == nil && loops[i] != nil
        }
        snapshot.step = max(0, stepCounter - 1)
        let sps = lastSPS > 0 ? lastSPS : 1
        snapshot.position = running ? Double(stepCounter) - samplesToNextStep / sps : 0
        snapshot.running = running
        lock.unlock()
    }

    static func event(_ n: SeqNote, key: Int32) -> EngineEvent {
        var e = EngineEvent()
        e.kind = .noteOn
        e.key = key
        e.note = Float(n.note)
        e.value = min(max(n.velocity * 0.82, 0), 1)   // birçok iz üst üste binince pay bırak
        switch n.sound {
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
            e.root = Float(n.note - s.pitch)
            e.loop = false
            e.oneShot = false
            e.trimFrames = min(s.data.frames - 1, max(0, Int(s.trimSeconds * s.data.sampleRate)))
        }
        return e
    }
}

extension SeqNote.Sound {
    /// Süresi dolunca bırakılması gereken sesler
    public var isReleased: Bool {
        if case .drum = self { return false }
        return true
    }
    var needsRelease: Bool { isReleased }
}
