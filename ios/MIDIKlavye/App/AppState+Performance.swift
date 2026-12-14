import Foundation
import MIDICore

enum LooperState: Equatable {
    case idle        // boş
    case armed       // bir sonraki ölçüyü bekliyor
    case recording   // ilk kayıt
    case playing     // çalıyor
    case overdub     // üstüne ekliyor
}

extension AppState {
    // MARK: Kullanıcı sesi → nota (kırpma, perde, ters, seviye)

    func sampleNote(_ o: PadOverride) -> SeqNote? {
        guard case .sample(let id) = o.source, let pb = library.playback(id) else { return nil }
        var data = pb.data
        if o.reverse { data = reversedData(id, pb.data) }
        let base = max(0, pb.trimSeconds)
        let dur = max(0.02, pb.data.duration - base)
        var startS = base + dur * min(max(o.start, 0), 0.98)
        var endS = base + dur * min(max(o.end, o.start + 0.02), 1)
        if o.reverse {
            // ters seste kırpma aynalanır
            let total = pb.data.duration
            (startS, endS) = (total - endS, total - startS)
        }
        let ref = SampleRef(data: data, trimSeconds: startS, endSeconds: endS, pitch: o.pitch)
        let stepSeconds = 15 / settings.tempo
        let length = max(0.25, (endS - startS) * pow(2, -Double(o.pitch) / 12) / stepSeconds)
        return SeqNote(step: 0, length: length, note: 60, velocity: o.gain, sound: .sample(ref))
    }

    private func reversedData(_ id: UUID, _ d: SampleData) -> SampleData {
        if let r = reversedCache[id], r.frames == d.frames { return r }
        let r = d.reversed()
        reversedCache[id] = r
        return r
    }

    // MARK: Mikser

    static func loadMix() -> [MixChannel] {
        if let d = UserDefaults.standard.data(forKey: "mix.v1"),
           let v = try? JSONDecoder().decode([MixChannel].self, from: d), v.count == Sequencer.trackCount { return v }
        return Array(repeating: MixChannel(), count: Sequencer.trackCount)
    }

    static func saveMix(_ m: [MixChannel]) {
        if let d = try? JSONEncoder().encode(m) { UserDefaults.standard.set(d, forKey: "mix.v1") }
    }

    func applyMix() {
        for (t, ch) in mix.enumerated() {
            // 0.85 = normal seviye; kaydırıcı en üstte biraz daha yüksek
            sequencer.setMix(track: t, gain: min(1, ch.gain / 0.85), muted: ch.muted)
        }
    }

    func resetMix() { mix = Array(repeating: MixChannel(), count: Sequencer.trackCount) }

    // MARK: Looper

    var looperSteps: Int { looperBars * 16 }

    func looperButton() {
        haptic.impactOccurred()
        let st = sequencer.state
        switch looperState {
        case .idle:
            looperTake = []
            if !looperLayers.isEmpty {
                // durdurulmuş looper'ı tekrar çal
                relaunchLooper()
                looperState = .playing
            } else if st.running {
                // hemen kaydet: loop fazı genel ölçüye bağlı olduğu için nereden başlarsan başla tempoda kalır
                looperStart = st.position
                looperState = .recording
            } else {
                // saat çalışmıyorsa boş bir loop ile başlat: kayıt hemen başlar
                sequencer.launch(track: Sequencer.looperTrack, loop: SeqLoop(steps: looperSteps, notes: []))
                looperStart = 0
                looperState = .recording
            }
        case .armed:
            looperState = .idle
        case .recording:
            finishTake()
        case .playing:
            looperTake = []
            looperTakePads = []
            looperStart = st.position
            looperState = .overdub
        case .overdub:
            finishTake()
        }
        startPolling()
    }

    func looperUndo() {
        guard !looperLayers.isEmpty else { return }
        if looperState == .overdub || looperState == .recording { looperTake = [] }
        looperLayers.removeLast()
        if !looperPadLayers.isEmpty { looperPadLayers.removeLast() }
        looperTakePads = []
        if looperLayers.isEmpty {
            looperClear()
        } else {
            looperState = .playing
            relaunchLooper()
        }
    }

    func looperClear() {
        looperLayers = []
        looperTake = []
        looperPadLayers = []
        looperTakePads = []
        looperHeld = [:]
        looperState = .idle
        looperProgress = 0
        sequencer.launch(track: Sequencer.looperTrack, loop: nil)
    }

    func setLooperBars(_ bars: Int) {
        guard looperState == .idle else { return }
        looperBars = bars
    }

    private func finishTake() {
        let pos = sequencer.state.position
        for (_, h) in looperHeld where h.index < looperTake.count {
            looperTake[h.index].length = max(0.25, pos - h.start)
        }
        looperHeld = [:]
        if !looperTake.isEmpty {
            looperLayers.append(looperTake)
            looperPadLayers.append(looperTakePads)
        }
        looperTake = []
        looperTakePads = []
        if looperLayers.isEmpty {
            looperClear()
        } else {
            looperState = .playing
            relaunchLooper()
        }
    }

    func relaunchLooper(including take: [SeqNote] = []) {
        let notes = looperLayers.flatMap { $0 } + take
        sequencer.launch(track: Sequencer.looperTrack, loop: SeqLoop(steps: looperSteps, notes: notes))
    }

    /// Pad vuruşunu looper'a yaz (16'lığa yuvarlanır)
    func recordHit(_ notes: [SeqNote], velocity: Float, column: Int, row: Int, hold: Bool) {
        guard looperState == .recording || looperState == .overdub || looperState == .armed else { return }
        let pos = sequencer.state.position
        // ölçü başından hemen önceki vuruşlar ilk adıma sayılır
        if looperState == .armed {
            guard pos >= looperStart - 0.5 else { return }
            looperState = .recording
        }
        let q = Int(pos.rounded())
        let steps = looperSteps
        let gain = mix[column].muted ? 0 : mix[column].gain
        guard gain > 0 else { return }
        for n in notes {
            var r = n
            r.step = ((q + n.step) % steps + steps) % steps
            r.velocity = min(1, n.velocity * (0.55 + velocity * 0.45) * gain)
            if r.length >= Double(steps) { r.length = Double(steps) - 0.5 }
            looperTake.append(r)
            looperTakePads.append(LooperPad(step: r.step, column: column, row: row))
            if hold { looperHeld[column * 8 + row] = (looperTake.count - 1, pos) }
        }
        relaunchLooper(including: looperTake)
    }

    func finishHeldHit(column: Int, row: Int) {
        guard let h = looperHeld.removeValue(forKey: column * 8 + row), h.index < looperTake.count else { return }
        let pos = sequencer.state.position
        looperTake[h.index].length = min(Double(looperSteps) - 0.5, max(0.25, pos - h.start))
        relaunchLooper(including: looperTake)
    }

    /// Kayıt süresini izler (poll içinden çağrılır)
    func looperTick(_ st: Sequencer.Snapshot) {
        let steps = Double(looperSteps)
        switch looperState {
        case .idle:
            if looperProgress != 0 { looperProgress = 0 }
        case .armed:
            if st.position >= looperStart - 0.01 { looperState = .recording }
            looperProgress = 0
        case .recording:
            let p = (st.position - looperStart) / steps
            looperProgress = min(1, max(0, p))
            if p >= 1 { finishTake() }
        case .overdub:
            let p = (st.position - looperStart) / steps
            looperProgress = min(1, max(0, p))
            if p >= 1 { finishTake() }
        case .playing:
            looperProgress = st.running ? (st.position.truncatingRemainder(dividingBy: steps)) / steps : 0
        }
    }

    var looperActive: Bool { looperState != .idle }

    // MARK: Kullanıcı kitleri

    func lookupKit(_ id: String) -> SoundKit {
        if let uk = userKits.first(where: { $0.id == id }) { return AppState.makeKit(uk) }
        return SoundKits.kit(id)
    }

    static func makeKit(_ uk: UserKit) -> SoundKit {
        let base = SoundKits.kit(uk.baseID)
        return SoundKit(id: uk.id, name: uk.name, bpm: uk.tempo, swing: base.swing, keyName: base.keyName, pads: base.pads)
    }

    var isUserKit: Bool { userKits.contains { $0.id == kit.id } }

    /// Şu anki kiti (pad ayarlarıyla) yeni bir adla kaydet ve ona geç
    func saveKitAs(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let baseID = userKits.first { $0.id == kit.id }?.baseID ?? kit.id
        let uk = UserKit(id: "user-" + UUID().uuidString, name: trimmed, baseID: baseID, tempo: settings.tempo)
        copyOverrides(from: kit.id, to: uk.id)
        userKits.append(uk)
        UserKit.save(userKits)
        selectKit(uk.id)
    }

    func renameKit(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = userKits.firstIndex(where: { $0.id == id }) else { return }
        userKits[i].name = trimmed
        UserKit.save(userKits)
        if kit.id == id { kit = AppState.makeKit(userKits[i]) }
    }

    func deleteKit(_ id: String) {
        guard let i = userKits.firstIndex(where: { $0.id == id }) else { return }
        let base = userKits[i].baseID
        userKits.remove(at: i)
        UserKit.save(userKits)
        padOverrides = padOverrides.filter { !$0.key.hasPrefix(id + ".") }
        PadOverrideStore.save(padOverrides)
        if kit.id == id { selectKit(base) }
    }

    /// Kit tempo değişince kayıtlı kite yaz
    func storeKitTempo() {
        guard let i = userKits.firstIndex(where: { $0.id == kit.id }), userKits[i].tempo != settings.tempo else { return }
        userKits[i].tempo = settings.tempo
        UserKit.save(userKits)
    }

    private func copyOverrides(from: String, to: String) {
        for (k, v) in padOverrides where k.hasPrefix(from + ".") {
            padOverrides[to + k.dropFirst(from.count)] = v
        }
        PadOverrideStore.save(padOverrides)
    }

    // MARK: Paylaşım (.midikit)

    /// Şu anki kiti, içindeki kullanıcı sesleriyle tek bir dosyaya yazar
    func exportKit() throws -> URL {
        var overrides: [String: PadOverride] = [:]
        var soundIDs = Set<UUID>()
        for (k, v) in padOverrides where k.hasPrefix(kit.id + ".") {
            overrides[String(k.dropFirst(kit.id.count + 1))] = v
            if case .sample(let id) = v.source { soundIDs.insert(id) }
        }
        var sounds: [KitPackage.Sound] = []
        for id in soundIDs {
            guard let item = library.item(id) else { continue }
            let url = library.folder.appendingPathComponent(item.fileName)
            guard let data = try? Data(contentsOf: url) else { continue }
            sounds.append(.init(id: id, name: item.name, ext: url.pathExtension, data: data))
        }
        let baseID = userKits.first { $0.id == kit.id }?.baseID ?? kit.id
        let pkg = KitPackage(name: kitDisplayName, baseID: baseID, tempo: settings.tempo, overrides: overrides, sounds: sounds)
        let data = try PropertyListEncoder().encode(pkg)
        let safe = kitDisplayName.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).midikit")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// .midikit dosyasını içe aktarır; seslerini kütüphaneye ekler ve kite geçer
    func importKit(from url: URL) async throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let pkg = try PropertyListDecoder().decode(KitPackage.self, from: data)
        var idMap: [UUID: UUID] = [:]
        for s in pkg.sounds {
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent(s.name.replacingOccurrences(of: "/", with: "-"))
                .appendingPathExtension(s.ext.isEmpty ? "m4a" : s.ext)
            try s.data.write(to: tmp, options: .atomic)
            if let item = try? await library.importFile(tmp) { idMap[s.id] = item.id }
            try? FileManager.default.removeItem(at: tmp)
        }
        let uk = UserKit(id: "user-" + UUID().uuidString, name: pkg.name, baseID: pkg.baseID, tempo: pkg.tempo)
        for (k, var v) in pkg.overrides {
            if case .sample(let old) = v.source {
                guard let new = idMap[old] else { continue }
                v.source = .sample(new)
            }
            padOverrides[uk.id + "." + k] = v
        }
        PadOverrideStore.save(padOverrides)
        userKits.append(uk)
        UserKit.save(userKits)
        selectKit(uk.id)
    }
}

// MARK: - Video için performans günlüğü

extension AppState {
    func startPerformanceLog() {
        perfLog = PerformanceLog(kitName: kitDisplayName, tempo: settings.tempo)
        logTimer?.invalidate()
        logFrame()
        logTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.logFrame() }
        }
    }

    private var logTime: Double { recordingStarted.map { Date().timeIntervalSince($0) } ?? 0 }

    private func logFrame() {
        guard perfLog != nil else { return }
        let t = logTime
        let st = sequencer.state
        let fs = faces.map { PerformanceLog.Face(color: $0.color, label: $0.label, empty: $0.empty) }
        if perfLog!.faces.last?.faces != fs { perfLog!.faces.append(.init(t: t, faces: fs)) }
        // looper'ın çaldığı vuruşların padlerini de yak
        if !looperPadLayers.isEmpty && st.running && (looperState == .playing || looperState == .overdub) {
            let steps = looperSteps
            let from = Int(lastLogBeat.rounded(.down)) + 1
            let to = Int(st.position.rounded(.down))
            if to >= from && to - from < 64 {
                for step in from...to {
                    let local = ((step % steps) + steps) % steps
                    for layer in looperPadLayers { for p in layer where p.step == local {
                        perfLog!.hits.append(.init(t: t, column: p.column, row: p.row))
                    } }
                }
            }
        }
        lastLogBeat = st.position
        let sounding = Array(soundingRow.prefix(8))
        perfLog!.frames.append(.init(t: t, sounding: sounding, beat: st.position, running: st.running))
    }

    func logHit(column: Int, row: Int) {
        guard perfLog != nil else { return }
        perfLog!.hits.append(.init(t: logTime, column: column, row: row))
    }
}

struct LooperPad { let step: Int; let column: Int; let row: Int }
