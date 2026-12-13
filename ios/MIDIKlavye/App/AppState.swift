import SwiftUI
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
    @Published private(set) var kit: SoundKit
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
    private var midiRepeatTimers: [Int32: DispatchSourceTimer] = [:]
    private var springTimer: Timer?
    private let haptic = UIImpactFeedbackGenerator(style: .rigid)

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
        #if DEBUG
        applyScreenshotFlags()
        #endif
    }

    #if DEBUG
    /// Yalnızca hata ayıklama: CI'da ekran görüntüsü için başlangıç durumu (ör. `-uiMode pads -uiPadStyle grid`)
    private func applyScreenshotFlags() {
        let d = UserDefaults.standard
        if let m = d.string(forKey: "uiMode"), let mode = PlayMode(rawValue: m) { settings.mode = mode }
        if let s = d.string(forKey: "uiPadStyle"), let style = PadStyle(rawValue: s) { settings.padStyle = style }
        if let l = d.string(forKey: "uiPadLayout"), let layout = PadLayout(rawValue: l) { settings.padLayout = layout }
        if let notes = d.string(forKey: "uiPressNotes") {
            pressedNotes = Set(notes.split(separator: ",").compactMap { Int($0) })
            lastNote = pressedNotes.max()
            lastVelocity = 100
        }
        if d.bool(forKey: "uiSustain") { sustain = true }
        if d.object(forKey: "uiPitch") != nil { pitchBend = d.float(forKey: "uiPitch") }
        if d.object(forKey: "uiMod") != nil { modulation = d.float(forKey: "uiMod") }
        if let k = d.string(forKey: "uiKit") { selectKit(k) }
        if let rows = d.string(forKey: "uiLaunch") {
            for (c, r) in rows.split(separator: ",").enumerated() { if let r = Int(r), r >= 0 { tapSoundpad(column: c, row: r) } }
        }
    }
    #endif

    private func settingsChanged(from old: AppSettings) {
        settings.save()
        if settings.volume != old.volume { audio.synth.setVolume(settings.volume) }
        if settings.bendRange != old.bendRange { audio.synth.bendRangeCents = Float(settings.bendRange * 100) }
        if settings.tempo != old.tempo { sequencer.setTempo(bpm: settings.tempo, swing: kit.swing) }
        if settings.metronome != old.metronome { sequencer.setMetronome(settings.metronome) }
        if settings.instrument != old.instrument || settings.midiOut != old.midiOut || settings.midiChannel != old.midiChannel {
            allNotesOff()
        }
        applyMIDISettings()
    }

    private func applyMIDISettings() {
        midi.outputEnabled = settings.midiOut
        midi.destinationID = settings.midiDestination
    }

    private func newKey() -> Int32 {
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
        for (_, t) in midiRepeatTimers { t.cancel() }
        midiRepeatTimers.removeAll()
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

    // MARK: Padler

    struct PadHit {
        let key: Int32
        let pad: Int
        let midiNote: Int
        let channel: Int
        let sentMIDI: Bool
        let mode: PadMode
        let isDrum: Bool
    }

    func padDown(_ index: Int, velocity: Float) -> PadHit? {
        guard settings.pads.indices.contains(index) else { return nil }
        let pad = settings.pads[index]
        let k = newKey()
        let channel = pad.isDrum && settings.drumsOnChannel10 ? 10 : settings.midiChannel
        let send = settings.midiOut
        let repeatEvery = settings.repeatOn ? settings.repeatInterval : 0

        if send {
            midi.noteOn(pad.midiNote, velocity: velocity, channel: channel)
            if repeatEvery > 0 { startMIDIRepeat(key: k, note: pad.midiNote, velocity: velocity, channel: channel, interval: repeatEvery) }
        }
        if !send || settings.localSound {
            var instrument: EngineInstrument?
            switch pad.source {
            case .drum(let d): instrument = .drum(d)
            case .synth(let p): instrument = .synth(p)
            case .sample(let id): instrument = library.playback(id, oneShot: pad.mode == .oneShot).map { .sample($0) }
            }
            if let instrument {
                audio.synth.noteOn(key: k, note: pad.note, velocity: velocity, instrument: instrument, repeatEvery: repeatEvery)
                // tek vuruş synth padleri kendiliğinden bırakılır
                if pad.mode == .oneShot, case .synth = pad.source, repeatEvery == 0 {
                    let synth = audio.synth
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { synth.noteOff(key: k) }
                }
            }
        }
        if settings.haptics { haptic.impactOccurred(intensity: CGFloat(0.35 + velocity * 0.65)) }
        lastNote = pad.midiNote
        lastVelocity = Int((velocity * 127).rounded())
        return PadHit(key: k, pad: index, midiNote: pad.midiNote, channel: channel, sentMIDI: send, mode: pad.mode, isDrum: pad.isDrum)
    }

    func padUp(_ hit: PadHit) {
        midiRepeatTimers.removeValue(forKey: hit.key)?.cancel()
        // tekrar açıksa her zaman durdur; değilse yalnızca "basılı tut" modunda
        if hit.mode == .hold || settings.repeatOn { audio.synth.noteOff(key: hit.key) }
        if hit.sentMIDI { midi.noteOff(hit.midiNote, channel: hit.channel) }
    }

    private func startMIDIRepeat(key: Int32, note: Int, velocity: Float, channel: Int, interval: Double) {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(1))
        let midi = self.midi
        timer.setEventHandler {
            midi.noteOff(note, channel: channel)
            midi.noteOn(note, velocity: velocity, channel: channel)
        }
        timer.resume()
        midiRepeatTimers[key] = timer
    }

    func previewPad(_ pad: Pad) {
        let k = newKey()
        var instrument: EngineInstrument?
        switch pad.source {
        case .drum(let d): instrument = .drum(d)
        case .synth(let p): instrument = .synth(p)
        case .sample(let id): instrument = library.playback(id, oneShot: true).map { .sample($0) }
        }
        guard let instrument else { return }
        audio.synth.noteOn(key: k, note: pad.note, velocity: 0.9, instrument: instrument)
        let synth = audio.synth
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { synth.noteOff(key: k) }
    }

    func padLabel(_ pad: Pad) -> String {
        switch pad.source {
        case .drum(let d): return Names.drum(d)
        case .synth(let p): return Names.synth(p) + " " + Theory.name(pad.note, style: settings.labels == .solfege ? .solfege : .letter)
        case .sample(let id): return library.item(id)?.name ?? String(localized: "(deleted sound)")
        }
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
        kit = SoundKits.kit(id)
        settings.kitID = id
        settings.tempo = kit.bpm
        sequencer.setTempo(bpm: kit.bpm, swing: kit.swing)
        // çalan loop'lar yeni kitin aynı satırlarıyla bir sonraki ölçüde devam eder
        for t in 0..<Sequencer.trackCount {
            if let r = launchedRow[t], case .loop(let l) = kit.pad(column: t, row: r).action {
                sequencer.launch(track: t, loop: l)
            }
        }
        startPolling()
    }

    func tapSoundpad(column: Int, row: Int, velocity: Float = 0.9) {
        guard (0..<8).contains(column), (0..<8).contains(row) else { return }
        let pad = kit.pad(column: column, row: row)
        switch pad.action {
        case .loop(let loop):
            guard let track = KitColumn(rawValue: column)?.track else { return }
            if launchedRow[track] == row {
                launchedRow[track] = nil
                sequencer.launch(track: track, loop: nil)
            } else {
                launchedRow[track] = row
                sequencer.launch(track: track, loop: loop)
            }
            startPolling()
        case .oneShot(let notes):
            playOneShot(notes, velocity: velocity)
        }
        if settings.haptics { haptic.impactOccurred(intensity: CGFloat(0.4 + velocity * 0.6)) }
    }

    private func playOneShot(_ notes: [SeqNote], velocity: Float) {
        let stepSeconds = 60 / settings.tempo / 4
        for n in notes {
            let k = newKey()
            let inst: EngineInstrument
            switch n.sound {
            case .drum(let d): inst = .drum(d)
            case .synth(let p): inst = .synth(p)
            }
            audio.synth.noteOn(key: k, note: n.note, velocity: n.velocity * (0.55 + velocity * 0.45), instrument: inst)
            if case .synth = n.sound {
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

    /// Bir satırın tüm loop'larını başlatır (sahne). Satır zaten çalıyorsa durdurur.
    func launchScene(_ row: Int) {
        let loopTracks = (0..<8).compactMap { KitColumn(rawValue: $0)?.track }
        let allOn = loopTracks.allSatisfy { launchedRow[$0] == row }
        for t in loopTracks {
            if allOn {
                launchedRow[t] = nil
                sequencer.launch(track: t, loop: nil)
            } else if case .loop(let l) = kit.pad(column: t, row: row).action {
                launchedRow[t] = row
                sequencer.launch(track: t, loop: l)
            }
        }
        startPolling()
    }

    func stopColumn(_ column: Int) {
        guard let t = KitColumn(rawValue: column)?.track, launchedRow[t] != nil else { return }
        launchedRow[t] = nil
        sequencer.launch(track: t, loop: nil)
        startPolling()
    }

    func stopAllLoops() {
        launchedRow = Array(repeating: nil, count: Sequencer.trackCount)
        sequencer.stopAll()
        startPolling()
    }

    /// Ritim (klavye/pad modunda): kitin davul loop'u
    func toggleRhythm(row: Int? = nil) {
        if let r = row ?? (launchedRow[0] == nil ? 0 : nil) {
            if case .loop(let l) = kit.pad(column: 0, row: r).action {
                launchedRow[0] = r
                sequencer.launch(track: 0, loop: l)
            }
        } else {
            launchedRow[0] = nil
            sequencer.launch(track: 0, loop: nil)
        }
        startPolling()
    }

    var anyLoopLaunched: Bool { launchedRow.contains { $0 != nil } }

    func nudgeTempo(_ delta: Double) {
        settings.tempo = min(240, max(40, (settings.tempo + delta).rounded()))
    }

    func tapTempo() {
        let now = Date()
        tapTimes = tapTimes.filter { now.timeIntervalSince($0) < 2.5 } + [now]
        guard tapTimes.count >= 3 else { return }
        let intervals = zip(tapTimes.dropFirst(), tapTimes).map { $0.timeIntervalSince($1) }
        let avg = intervals.reduce(0, +) / Double(intervals.count)
        settings.tempo = min(240, max(40, (60 / avg).rounded()))
    }

    private func startPolling() {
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
        if st.running != transportRunning { transportRunning = st.running }
        let idle = !st.running && !anyLoopLaunched && !st.queuedOn.contains(true)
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
            recordingStarted = nil
            recordings.reload()
            lastSavedRecording = recordings.items.first?.url
        } else {
            recordings.stop()
            let url = recordings.newURL()
            do {
                try audio.startCapture(to: url)
                isRecording = true
                recordingStarted = Date()
            } catch {
                print("Kayıt başlatılamadı: \(error)")
            }
        }
    }
}
