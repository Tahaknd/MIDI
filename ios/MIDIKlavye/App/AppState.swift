import SwiftUI
import Combine
import UIKit
import MIDICore

/// Uygulamanın merkezi durumu: çalınan notalar, sustain, tekerlekler, padler, MIDI yönlendirme.
@MainActor
final class AppState: ObservableObject {
    @Published var settings: AppSettings {
        didSet { settingsChanged(from: oldValue) }
    }
    @Published private(set) var sustain = false
    @Published private(set) var pressedNotes: Set<Int> = []
    @Published private(set) var lastNote: Int?
    @Published private(set) var lastVelocity = 0
    @Published private(set) var pitchBend: Float = 0
    @Published private(set) var modulation: Float = 0
    @Published var padEditing = false

    // Soundpad / ritim
    @Published var kit: SoundKit
    @Published private(set) var launchedRow: [Int?] = Array(repeating: nil, count: Sequencer.trackCount)
    @Published private(set) var soundingRow: [Int?] = Array(repeating: nil, count: Sequencer.trackCount)
    @Published private(set) var transportRunning = false

    // Performans kaydı
    @Published private(set) var isRecording = false
    @Published private(set) var recordingStarted: Date?
    @Published var lastSavedRecording: URL?
    let recordings = RecordingsStore()
    private var pollTimer: Timer?
    private var tapTimes: [Date] = []
    /// TAP'e art arda kaç kez dokunuldu (ekranda gösterilir)
    @Published private(set) var tapCount = 0
    var heldKeys: [Int: Int32] = [:]
    @Published var padOverrides: [String: PadOverride] = PadOverrideStore.load()
    @Published var userKits: [UserKit] = UserKit.load()
    @Published var mix: [MixChannel] = AppState.loadMix() { didSet { applyMix(); AppState.saveMix(mix) } }
    @Published var fxFilter: Float = 0 { didSet { audio.setFilter(fxFilter) } }
    @Published var fxReverb: Float = 0 { didSet { audio.setReverb(fxReverb) } }
    @Published var fxDelay: Float = 0 { didSet { audio.setDelay(fxDelay, bpm: settings.tempo) } }
    // looper
    @Published var looperState: LooperState = .idle
    @Published var looperBars = 2
    @Published var looperLayers: [[SeqNote]] = []
    @Published var looperProgress: Double = 0
    var looperStart: Double = 0
    var looperTake: [SeqNote] = []
    var looperHeld: [Int: (index: Int, start: Double)] = [:]
    var reversedCache: [UUID: SampleData] = [:]
    var perfLog: PerformanceLog?
    var logTimer: Timer?
    var recordingURL: URL?
    var looperPadLayers: [[LooperPad]] = []
    var looperTakePads: [LooperPad] = []
    var lastLogBeat: Double = 0
    let hitFlash = PassthroughSubject<(Int, Int), Never>()
    /// Demo/ekran görüntüsü: açılacak ekran ("mixer", "help", "recordings", "pad:c,r")
    @Published var demoOpen: String?
    @Published var showOnboarding = !UserDefaults.standard.bool(forKey: "onboarded.v1")
    @Published var editingPads = false

    let audio = AudioController()
    let midi = MIDIManager()
    let library = SampleLibrary()
    let recorder = Recorder()

    private struct ActiveNote {
        var note: Int
        var sentMIDI: Bool
        var channel: Int
        var sounding: Bool
    }
    private var active: [Int32: ActiveNote] = [:]
    private var sustained: Set<Int32> = []
    private var nextKey: Int32 = 1
    private var springTimer: Timer?
    let haptic = UIImpactFeedbackGenerator(style: .rigid)

    init() {
        let loaded = AppSettings.load()
        settings = loaded
        kit = SoundKits.kit(loaded.kitID)
        audio.synth.setVolume(settings.volume)
        audio.synth.bendRangeCents = Float(settings.bendRange * 100)
        applyMIDISettings()
        midi.onMessage = { [weak self] status, d1, d2 in
            Task { @MainActor in self?.handleMIDI(status, d1, d2) }
        }
        haptic.prepare()
        sequencer.setTempo(bpm: settings.tempo, swing: kit.swing)
        sequencer.setMetronome(settings.metronome)
        applyMix()
        if kit.id != settings.kitID, let uk = userKits.first(where: { $0.id == settings.kitID }) { kit = AppState.makeKit(uk) }
        #if DEBUG
        applyScreenshotFlags()
        #endif
    }

    #if DEBUG
    /// Yalnızca hata ayıklama: CI'da ekran görüntüsü için başlangıç durumu (ör. `-uiMode pads -uiPadStyle grid`)
    private func applyScreenshotFlags() {
        let d = UserDefaults.standard
        if let notes = d.string(forKey: "uiPressNotes") {
            pressedNotes = Set(notes.split(separator: ",").compactMap { Int($0) })
            lastNote = pressedNotes.max()
            lastVelocity = 100
        }
        if let ps = d.string(forKey: "uiPadStyle"), let st = PadStyle(rawValue: ps) { settings.padStyle = st }
        if d.bool(forKey: "uiSustain") { sustain = true }
        if d.object(forKey: "uiPitch") != nil { pitchBend = d.float(forKey: "uiPitch") }
        if d.object(forKey: "uiMod") != nil { modulation = d.float(forKey: "uiMod") }
        if d.string(forKey: "uiKit") != nil || d.bool(forKey: "uiNoOnboarding") { showOnboarding = false }
        if d.bool(forKey: "selfTest") { Task { @MainActor in await SelfTest.run(self) } }
        if d.string(forKey: "uiScene") != nil || d.bool(forKey: "uiDemo") { showOnboarding = false; Task { @MainActor in await Demo.run(self) } }
        if let k = d.string(forKey: "uiKit") { selectKit(k) }
        if let rows = d.string(forKey: "uiLaunch") {
            for (c, r) in rows.split(separator: ",").enumerated() { if let r = Int(r), r >= 0 { padDown(column: c, row: r) } }
        }
    }
    #endif

    private func settingsChanged(from old: AppSettings) {
        settings.save()
        if settings.volume != old.volume { audio.synth.setVolume(settings.volume) }
        if settings.bendRange != old.bendRange { audio.synth.bendRangeCents = Float(settings.bendRange * 100) }
        if settings.tempo != old.tempo {
            sequencer.setTempo(bpm: settings.tempo, swing: kit.swing)
            audio.setDelay(fxDelay, bpm: settings.tempo)
            storeKitTempo()
        }
        if settings.metronome != old.metronome {
            sequencer.setMetronome(settings.metronome)
            audio.start()
            startPolling()
        }
        if settings.instrument != old.instrument || settings.midiOut != old.midiOut || settings.midiChannel != old.midiChannel {
            allNotesOff()
        }
        applyMIDISettings()
    }

    private func applyMIDISettings() {
        midi.outputEnabled = settings.midiOut
        midi.destinationID = settings.midiDestination
    }

    func newKey() -> Int32 {
        nextKey = nextKey >= Int32.max - 1 ? 1 : nextKey + 1
        return nextKey
    }

    // MARK: Enstrüman

    func currentInstrument() -> EngineInstrument {
        switch settings.instrument {
        case .synth(let p): return .synth(p)
        case .sample(let id): return library.playback(id).map { .sample($0) } ?? .synth(.piano)
        }
    }

    var instrumentName: String {
        switch settings.instrument {
        case .synth(let p): return Names.synth(p)
        case .sample(let id): return library.item(id)?.name ?? Names.synth(.piano)
        }
    }

    // MARK: Klavye notaları

    @discardableResult
    func noteOn(_ note: Int, velocity: Float, key: Int32? = nil, fromMIDI: Bool = false) -> Int32 {
        let k = key ?? newKey()
        guard (0...127).contains(note) else { return k }
        if active[k] != nil { noteOff(k) }
        sustained.remove(k)
        let send = !fromMIDI && settings.midiOut
        if send { midi.noteOn(note, velocity: velocity, channel: settings.midiChannel) }
        let sound = !send || settings.localSound
        if sound { audio.synth.noteOn(key: k, note: note, velocity: velocity, instrument: currentInstrument()) }
        active[k] = ActiveNote(note: note, sentMIDI: send, channel: settings.midiChannel, sounding: sound)
        pressedNotes.insert(note)
        lastNote = note
        lastVelocity = Int((velocity * 127).rounded())
        return k
    }

    func noteOff(_ key: Int32) {
        guard let a = active.removeValue(forKey: key) else { return }
        if a.sentMIDI { midi.noteOff(a.note, channel: a.channel) }
        if a.sounding {
            if sustain { sustained.insert(key) } else { audio.synth.noteOff(key: key) }
        }
        if !active.values.contains(where: { $0.note == a.note }) { pressedNotes.remove(a.note) }
    }

    func setSustain(_ on: Bool, fromMIDI: Bool = false) {
        guard on != sustain else { return }
        sustain = on
        if !on {
            for k in sustained { audio.synth.noteOff(key: k) }
            sustained.removeAll()
        }
        if !fromMIDI && settings.midiOut { midi.controlChange(64, value: on ? 127 : 0, channel: settings.midiChannel) }
    }

    func allNotesOff() {
        for k in Array(active.keys) { noteOff(k) }
        sustained.removeAll()
        sustain = false
        audio.synth.allNotesOff()
        pressedNotes.removeAll()
    }

    func changeOctave(_ delta: Int) {
        settings.octave = min(8, max(0, settings.octave + delta))
    }

    // MARK: Tekerlekler

    func setPitchBend(_ v: Float, fromMIDI: Bool = false) {
        springTimer?.invalidate()
        pitchBend = v
        audio.synth.setPitchBend(v)
        if !fromMIDI && settings.midiOut { midi.pitchBend(v, channel: settings.midiChannel) }
    }

    /// Pitch tekerleği bırakılınca yay gibi ortaya döner
    func releasePitchWheel() {
        springTimer?.invalidate()
        springTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self else { timer.invalidate(); return }
                var v = self.pitchBend * 0.62
                if abs(v) < 0.01 { v = 0; timer.invalidate() }
                self.pitchBend = v
                self.audio.synth.setPitchBend(v)
                if self.settings.midiOut { self.midi.pitchBend(v, channel: self.settings.midiChannel) }
            }
        }
    }

    func setModulation(_ v: Float, fromMIDI: Bool = false) {
        modulation = v
        audio.synth.setModulation(v)
        if !fromMIDI && settings.midiOut { midi.controlChange(1, value: Int(v * 127), channel: settings.midiChannel) }
    }

    // MARK: Ses önizleme

    func preview(sound id: UUID) {
        guard let pb = library.playback(id, oneShot: true) else { return }
        let k = newKey()
        audio.synth.noteOn(key: k, note: pb.rootNote, velocity: 0.9, instrument: .sample(pb))
    }

    func deleteSound(_ id: UUID) {
        if settings.instrument == .sample(id) { settings.instrument = .synth(.piano) }
        library.remove(id)
    }

    // MARK: Gelen MIDI

    private func handleMIDI(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        guard settings.midiIn else { return }
        let kind = status & 0xF0
        let channel = Int(status & 0x0F) + 1
        let note = Int(d1)
        let key = -Int32(note) - 1
        switch kind {
        case 0x90 where d2 > 0:
            let vel = Float(d2) / 127
            if channel == 10, let drum = DrumID.fromGM(note) {
                audio.synth.noteOn(key: key - 200, note: note, velocity: vel, instrument: .drum(drum))
                lastNote = note
                lastVelocity = Int(d2)
            } else {
                noteOn(note, velocity: vel, key: key, fromMIDI: true)
            }
        case 0x80, 0x90:
            noteOff(key)
        case 0xB0:
            switch d1 {
            case 64: setSustain(d2 >= 64, fromMIDI: true)
            case 1: setModulation(Float(d2) / 127, fromMIDI: true)
            case 120, 123: allNotesOff()
            default: break
            }
        case 0xE0:
            let raw = Int(d2) << 7 | Int(d1)
            setPitchBend(Float(raw - 8192) / 8192, fromMIDI: true)
        default:
            break
        }
    }

    // MARK: Soundpad

    var sequencer: Sequencer { audio.synth.sequencer }

    func selectKit(_ id: String) {
        guard id != kit.id || settings.kitID != id else { return }
        kit = lookupKit(id)
        settings.kitID = id
        settings.tempo = kit.bpm
        sequencer.setTempo(bpm: kit.bpm, swing: kit.swing)
        // çalan loop'lar yeni kitin aynı satırlarıyla bir sonraki ölçüde devam eder
        for t in 0..<Sequencer.trackCount {
            guard let r = launchedRow[t] else { continue }
            if let l = loop(column: t, row: r) {
                sequencer.launch(track: t, loop: l)
            } else {
                launchedRow[t] = nil
                sequencer.launch(track: t, loop: nil)
            }
        }
        startPolling()
    }

    var kitDisplayName: String {
        kit.id == SoundKits.customID ? String(localized: "My Kit") : kit.name
    }

    // MARK: Pad ayarları

    func override(column: Int, row: Int) -> PadOverride? {
        padOverrides[PadOverride.key(kit: kit.id, column: column, row: row)]
    }

    func setOverride(_ o: PadOverride?, column: Int, row: Int) {
        let k = PadOverride.key(kit: kit.id, column: column, row: row)
        padOverrides[k] = o
        PadOverrideStore.save(padOverrides)
        // çalan loop değiştiyse yenile
        if launchedRow[column] == row {
            if let l = loop(column: column, row: row) { sequencer.launch(track: column, loop: l) } else { stopColumn(column) }
        }
    }

    /// Kitteki tüm özel ayarları sil
    func resetKitOverrides() {
        padOverrides = padOverrides.filter { !$0.key.hasPrefix(kit.id + ".") }
        PadOverrideStore.save(padOverrides)
    }

    func face(column: Int, row: Int) -> PadFace {
        if let o = override(column: column, row: row) {
            let color = o.color ?? column
            switch o.source {
            case .empty: return PadFace(color: color, label: "", empty: true, custom: true)
            case .drum(let d): return PadFace(color: color, label: Names.drum(d), empty: false, custom: true)
            case .sample(let id):
                let name = library.item(id)?.name ?? String(localized: "(deleted sound)")
                return PadFace(color: color, label: (o.mode == .loop ? "⟳ " : "") + name, empty: false, custom: true)
            }
        }
        let pad = kit.pad(column: column, row: row)
        switch pad.action {
        case .empty: return PadFace(color: column, label: "", empty: true, custom: false)
        case .oneShot(let notes):
            var label = pad.label
            if notes.count == 1, case .drum(let d) = notes[0].sound { label = Names.drum(d) }
            else if let fx = Names.fx(pad.label) { label = fx }
            return PadFace(color: column, label: label, empty: false, custom: false)
        case .loop: return PadFace(color: column, label: "", empty: false, custom: false)
        }
    }

    var faces: [PadFace] {
        (0..<8).flatMap { r in (0..<8).map { c in face(column: c, row: r) } }
    }

    /// Bu pad loop mu çalıyor (açılıp kapanan)
    func isLoopPad(column: Int, row: Int) -> Bool {
        if let o = override(column: column, row: row) {
            if case .sample = o.source { return o.mode == .loop }
            return false
        }
        if case .loop = kit.pad(column: column, row: row).action { return true }
        return false
    }

    private func loop(column: Int, row: Int) -> SeqLoop? {
        if let o = override(column: column, row: row) {
            guard o.mode == .loop, var note = sampleNote(o), case .sample(let ref) = note.sound else { return nil }
            // örneğin süresine en yakın ölçü sayısı (1, 2, 4, 8)
            let barSeconds = 240 / settings.tempo
            let usable = max(0.05, (ref.endSeconds ?? ref.data.duration) - ref.trimSeconds) * pow(2, -Double(o.pitch) / 12)
            let rawBars = usable / barSeconds
            let bars = [1, 2, 4, 8].min { abs(Double($0) - rawBars) < abs(Double($1) - rawBars) } ?? 1
            let steps = bars * 16
            note.length = Double(steps)
            return SeqLoop(steps: steps, notes: [note])
        }
        if case .loop(let l) = kit.pad(column: column, row: row).action { return l }
        return nil
    }

    // MARK: Çalma

    func padDown(column: Int, row: Int, velocity: Float = 0.9) {
        logHit(column: column, row: row)
        hitFlash.send((column, row))
        guard (0..<8).contains(column), (0..<8).contains(row) else { return }
        if let o = override(column: column, row: row) {
            switch o.source {
            case .empty:
                return
            case .drum(let d):
                let notes = [SeqNote(step: 0, note: d.gmNote, velocity: 0.95, sound: .drum(d))]
                playOneShot(notes, velocity: velocity, column: column)
                recordHit(notes, velocity: velocity, column: column, row: row, hold: false)
            case .sample:
                switch o.mode {
                case .loop: toggleLoop(column: column, row: row)
                case .oneShot, .hold:
                    guard let note = sampleNote(o) else { return }
                    if mix[column].muted { break }
                    let k = newKey()
                    heldKeys[column * 8 + row] = k
                    let inst: EngineInstrument
                    if case .sample(let ref) = note.sound {
                        inst = .sample(SamplePlayback(data: ref.data, rootNote: 60 - o.pitch, trimSeconds: ref.trimSeconds,
                                                      oneShot: o.mode == .oneShot, endSeconds: ref.endSeconds))
                    } else { return }
                    audio.synth.noteOn(key: k, note: 60, velocity: velocity * o.gain * mix[column].gain, instrument: inst)
                    recordHit([note], velocity: velocity, column: column, row: row, hold: o.mode == .hold)
                }
            }
        } else {
            switch kit.pad(column: column, row: row).action {
            case .empty: return
            case .loop: toggleLoop(column: column, row: row)
            case .oneShot(let notes):
                playOneShot(notes, velocity: velocity, column: column)
                recordHit(notes, velocity: velocity, column: column, row: row, hold: false)
            }
        }
        if settings.haptics { haptic.impactOccurred(intensity: CGFloat(0.4 + velocity * 0.6)) }
    }

    func padUp(column: Int, row: Int) {
        finishHeldHit(column: column, row: row)
        guard let k = heldKeys.removeValue(forKey: column * 8 + row) else { return }
        if override(column: column, row: row)?.mode == .hold { audio.synth.noteOff(key: k) }
    }

    func previewPad(column: Int, row: Int) {
        if isLoopPad(column: column, row: row), let l = loop(column: column, row: row) {
            // loop'un ilk ölçüsünü çal
            let stepSeconds = 60 / settings.tempo / 4
            for n in l.notes where n.step < 16 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(n.step) * stepSeconds) { [weak self] in
                    self?.playOneShot([SeqNote(step: 0, length: min(n.length, 16), note: n.note, velocity: n.velocity, sound: n.sound)], velocity: 0.9)
                }
            }
        } else {
            padDown(column: column, row: row)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.padUp(column: column, row: row) }
        }
    }

    private func toggleLoop(column: Int, row: Int) {
        if launchedRow[column] == row {
            launchedRow[column] = nil
            sequencer.launch(track: column, loop: nil)
        } else if let l = loop(column: column, row: row) {
            launchedRow[column] = row
            sequencer.launch(track: column, loop: l)
        }
        startPolling()
    }

    func playOneShot(_ notes: [SeqNote], velocity: Float, column: Int? = nil) {
        let stepSeconds = 60 / settings.tempo / 4
        for n in notes {
            let k = newKey()
            let inst: EngineInstrument
            switch n.sound {
            case .drum(let d): inst = .drum(d)
            case .synth(let p): inst = .synth(p)
            case .sample(let s): inst = .sample(SamplePlayback(data: s.data, rootNote: n.note, trimSeconds: s.trimSeconds))
            }
            var vel = n.velocity * (0.55 + velocity * 0.45)
            if let column {
                if mix[column].muted { continue }
                vel *= mix[column].gain
            }
            audio.synth.noteOn(key: k, note: n.note, velocity: vel, instrument: inst)
            if n.sound.isReleased {
                let synth = audio.synth
                DispatchQueue.main.asyncAfter(deadline: .now() + n.length * stepSeconds) { synth.noteOff(key: k) }
            }
            if settings.midiOut, case .drum(let d) = n.sound {
                midi.noteOn(d.gmNote, velocity: velocity, channel: 10)
                let midi = self.midi
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { midi.noteOff(d.gmNote, channel: 10) }
            }
        }
    }

    /// Bir satırdaki tüm loop padlerini başlatır (sahne). Satır zaten çalıyorsa durdurur.
    func launchScene(_ row: Int) {
        let cols = (0..<8).filter { isLoopPad(column: $0, row: row) }
        guard !cols.isEmpty else { return }
        let allOn = cols.allSatisfy { launchedRow[$0] == row }
        for c in cols {
            if allOn {
                launchedRow[c] = nil
                sequencer.launch(track: c, loop: nil)
            } else if let l = loop(column: c, row: row) {
                launchedRow[c] = row
                sequencer.launch(track: c, loop: l)
            }
        }
        startPolling()
    }

    func sceneLit(_ row: Int) -> Bool {
        let cols = (0..<8).filter { isLoopPad(column: $0, row: row) }
        return !cols.isEmpty && cols.allSatisfy { launchedRow[$0] == row }
    }

    func stopColumn(_ column: Int) {
        guard (0..<8).contains(column), launchedRow[column] != nil else { return }
        launchedRow[column] = nil
        sequencer.launch(track: column, loop: nil)
        startPolling()
    }

    func stopAllLoops() {
        launchedRow = Array(repeating: nil, count: Sequencer.trackCount)
        sequencer.stopAll()
        // looper katmanları saklanır; Looper butonu ya da Başlat tekrar çalar
        if (looperState == .recording || looperState == .overdub) && !looperTake.isEmpty {
            looperLayers.append(looperTake)
            looperPadLayers.append(looperTakePads)
        }
        looperTake = []
        looperTakePads = []
        looperHeld = [:]
        looperState = .idle
        startPolling()
    }

    /// Büyük Başlat butonu: bir şey çalıyorsa hepsini durdurur; yoksa ilk dolu satırı başlatır
    func playStopAll() { playStop() }

    func playStop() {
        if anyLoopLaunched || looperState != .idle { stopAllLoops(); return }
        if !looperLayers.isEmpty { looperButton(); return }
        if let r = (0..<8).first(where: { r in (0..<8).contains { isLoopPad(column: $0, row: r) } }) { launchScene(r) }
    }

    var anyLoopLaunched: Bool { launchedRow.contains { $0 != nil } }

    func nudgeTempo(_ delta: Double) {
        settings.tempo = min(240, max(40, (settings.tempo + delta).rounded()))
    }

    func tapTempo() {
        let now = Date()
        tapTimes = tapTimes.filter { now.timeIntervalSince($0) < 2.5 } + [now]
        tapCount = tapTimes.count
        haptic.impactOccurred()
        // her dokunuşta kısa bir tık: basıldığını duy
        playOneShot([SeqNote(step: 0, note: 37, velocity: 0.6, sound: .drum(.rim))], velocity: 0.7)
        let count = tapTimes.count
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if self.tapCount == count { self.tapCount = 0 }
        }
        guard tapTimes.count >= 3 else { return }
        let intervals = zip(tapTimes.dropFirst(), tapTimes).map { $0.timeIntervalSince($1) }
        let avg = intervals.reduce(0, +) / Double(intervals.count)
        settings.tempo = min(240, max(40, (60 / avg).rounded()))
    }

    func startPolling() {
        guard pollTimer == nil else { pollOnce(); return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollOnce() }
        }
        pollOnce()
    }

    private func pollOnce() {
        let st = sequencer.state
        var sounding = soundingRow
        for t in 0..<Sequencer.trackCount where !st.queuedOn[t] && !st.queuedOff[t] {
            sounding[t] = st.playing[t] ? (launchedRow[t] ?? sounding[t]) : nil
        }
        if sounding != soundingRow { soundingRow = sounding }
        looperTick(st)
        if st.running != transportRunning { transportRunning = st.running }
        let idle = !st.running && !anyLoopLaunched && !st.queuedOn.contains(true) && !looperActive
        if idle {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    // MARK: Performans kaydı

    func toggleRecording() {
        if isRecording {
            audio.stopCapture()
            isRecording = false
            let duration = recordingStarted.map { Date().timeIntervalSince($0) } ?? 0
            recordingStarted = nil
            logTimer?.invalidate()
            logTimer = nil
            if let url = recordingURL, var log = perfLog {
                log.tempo = settings.tempo
                log.save(for: url)
            }
            perfLog = nil
            recordingURL = nil
            recordings.reload()
            lastSavedRecording = recordings.items.first?.url
            ReviewPrompter.record(.recordingSaved(seconds: duration))
        } else {
            recordings.stop()
            let url = recordings.newURL()
            do {
                try audio.startCapture(to: url)
                isRecording = true
                recordingStarted = Date()
                recordingURL = url
                startPerformanceLog()
            } catch {
                print("Kayıt başlatılamadı: \(error)")
            }
        }
    }
}
