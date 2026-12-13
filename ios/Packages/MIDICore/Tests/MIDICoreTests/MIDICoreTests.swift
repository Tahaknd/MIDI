import XCTest
@testable import MIDICore

final class EngineTests: XCTestCase {
    let sr = 48000.0

    func render(_ e: SynthEngine, seconds: Double) -> [Float] {
        let total = Int(seconds * sr)
        var out = [Float](repeating: 0, count: total)
        var pos = 0
        var l = [Float](repeating: 0, count: 512)
        var r = [Float](repeating: 0, count: 512)
        while pos < total {
            let n = min(512, total - pos)
            l.withUnsafeMutableBufferPointer { lp in
                r.withUnsafeMutableBufferPointer { rp in
                    e.render(frames: n, left: lp.baseAddress!, right: rp.baseAddress!)
                }
            }
            for i in 0..<n { out[pos + i] = l[i]; XCTAssertEqual(l[i], r[i]) }
            pos += n
        }
        return out
    }

    func peak(_ x: [Float]) -> Float { x.reduce(0) { max($0, abs($1)) } }

    /// Pozitif yönde sıfır geçişlerinden frekans
    func frequency(_ x: [Float], from: Int, to: Int) -> Double {
        var crossings: [Int] = []
        for i in max(1, from)..<to where x[i - 1] < 0 && x[i] >= 0 { crossings.append(i) }
        guard crossings.count > 2 else { return 0 }
        return Double(crossings.count - 1) / (Double(crossings.last! - crossings.first!) / sr)
    }

    func sine(_ hz: Double, seconds: Double, rate: Double = 44100) -> SampleData {
        let n = Int(seconds * rate)
        return SampleData(samples: (0..<n).map { Float(sin(2 * .pi * hz * Double($0) / rate) * 0.5) }, sampleRate: rate)
    }

    func testAllSynthPresetsProduceSoundAndEnd() {
        for p in SynthPresetID.allCases {
            let e = SynthEngine(sampleRate: sr)
            e.noteOn(key: 1, note: 60, velocity: 0.9, instrument: .synth(p))
            let a = render(e, seconds: 0.6)
            XCTAssertFalse(a.contains { $0.isNaN || $0.isInfinite }, "\(p) NaN")
            XCTAssertGreaterThan(peak(a), 0.02, "\(p) sessiz")
            XCTAssertLessThanOrEqual(peak(a), 1.0)
            e.noteOff(key: 1)
            _ = render(e, seconds: 7)
            XCTAssertEqual(e.activeVoiceCount, 0, "\(p) bırakıldıktan sonra susmadı")
        }
    }

    func testAllDrumsProduceSoundAndEnd() {
        for d in DrumID.allCases {
            let e = SynthEngine(sampleRate: sr)
            e.noteOn(key: 1, note: 60, velocity: 1, instrument: .drum(d))
            let a = render(e, seconds: 2.5)
            XCTAssertFalse(a.contains { $0.isNaN || $0.isInfinite }, "\(d) NaN")
            XCTAssertGreaterThan(peak(a), 0.02, "\(d) sessiz")
            XCTAssertEqual(e.activeVoiceCount, 0, "\(d) bitmedi")
        }
    }

    func testVelocityMakesDrumLouder() {
        func level(_ v: Float) -> Float {
            let e = SynthEngine(sampleRate: sr)
            e.noteOn(key: 1, note: 60, velocity: v, instrument: .drum(.tomlo))
            return peak(render(e, seconds: 0.3))
        }
        XCTAssertGreaterThan(level(1.0), level(0.2) * 1.5)
    }

    func testSamplePitchFollowsKeyboard() {
        let e = SynthEngine(sampleRate: sr)
        let s = sine(220, seconds: 3)  // A3 = 57
        e.noteOn(key: 1, note: 69, velocity: 1, instrument: .sample(SamplePlayback(data: s, rootNote: 57)))
        let a = render(e, seconds: 1)
        XCTAssertEqual(frequency(a, from: 2000, to: 40000), 440, accuracy: 2)
    }

    func testPitchBendRaisesTwoSemitones() {
        let e = SynthEngine(sampleRate: sr)
        let s = sine(440, seconds: 3)
        e.setPitchBend(1)
        e.noteOn(key: 1, note: 69, velocity: 1, instrument: .sample(SamplePlayback(data: s, rootNote: 69)))
        let a = render(e, seconds: 1)
        XCTAssertEqual(frequency(a, from: 20000, to: 46000), 493.88, accuracy: 3)
    }

    func testSampleEndsAndLoops() {
        let e = SynthEngine(sampleRate: sr)
        let s = sine(440, seconds: 0.2)
        e.noteOn(key: 1, note: 69, velocity: 1, instrument: .sample(SamplePlayback(data: s, rootNote: 69)))
        _ = render(e, seconds: 0.5)
        XCTAssertEqual(e.activeVoiceCount, 0)
        e.noteOn(key: 2, note: 69, velocity: 1, instrument: .sample(SamplePlayback(data: s, rootNote: 69, loop: true)))
        let a = render(e, seconds: 1)
        XCTAssertEqual(e.activeVoiceCount, 1)
        XCTAssertGreaterThan(peak(Array(a[40000...])), 0.1)
    }

    func testNoteRepeatIsSampleAccurate() {
        let e = SynthEngine(sampleRate: sr)
        // 120 BPM 1/16 = 0.125 s
        e.noteOn(key: 1, note: 0, velocity: 1, instrument: .drum(.rim), repeatEvery: 0.125)
        let a = render(e, seconds: 0.6)
        e.noteOff(key: 1)
        let b = render(e, seconds: 0.5)
        // vuruş başlangıçları: sessizlikten sonra eşik aşımı
        var onsets: [Int] = []
        var quietFor = Int.max / 2
        for (i, x) in a.enumerated() {
            if abs(x) > 0.05 { if quietFor > 2000 { onsets.append(i) }; quietFor = 0 } else { quietFor += 1 }
        }
        XCTAssertEqual(onsets.count, 5, "\(onsets)")
        for k in 1..<onsets.count {
            XCTAssertEqual(Double(onsets[k] - onsets[k - 1]), 0.125 * sr, accuracy: 40)
        }
        XCTAssertLessThan(peak(Array(b[2400...])), 0.01, "bırakınca tekrar durmalı")
    }

    func testOneShotIgnoresNoteOff() {
        let e = SynthEngine(sampleRate: sr)
        let s = sine(440, seconds: 1)
        e.noteOn(key: 1, note: 69, velocity: 1, instrument: .sample(SamplePlayback(data: s, rootNote: 69, oneShot: true)))
        e.noteOff(key: 1)
        let a = render(e, seconds: 0.5)
        XCTAssertGreaterThan(peak(Array(a[20000...])), 0.1)
    }

    func testClosedHatChokesOpenHat() {
        let e = SynthEngine(sampleRate: sr)
        e.noteOn(key: 1, note: 0, velocity: 1, instrument: .drum(.openhat))
        _ = render(e, seconds: 0.05)
        XCTAssertEqual(e.activeVoiceCount, 1)
        e.noteOn(key: 2, note: 0, velocity: 1, instrument: .drum(.hat))
        _ = render(e, seconds: 0.2)
        XCTAssertEqual(e.activeVoiceCount, 0, "açık hi-hat susmadı")
    }

    func testVoiceStealing() {
        let e = SynthEngine(sampleRate: sr, maxVoices: 8)
        for k in 0..<20 { e.noteOn(key: Int32(k), note: 40 + k, velocity: 0.8, instrument: .synth(.organ)) }
        let a = render(e, seconds: 0.2)
        XCTAssertEqual(e.activeVoiceCount, 8)
        XCTAssertFalse(a.contains { $0.isNaN })
    }

    func testSameKeyRetriggerReleasesPrevious() {
        let e = SynthEngine(sampleRate: sr)
        e.noteOn(key: 5, note: 60, velocity: 0.8, instrument: .synth(.organ))
        e.noteOn(key: 5, note: 64, velocity: 0.8, instrument: .synth(.organ))
        _ = render(e, seconds: 1)
        XCTAssertEqual(e.activeVoiceCount, 1)
    }

    func testVolumeZeroIsSilent() {
        let e = SynthEngine(sampleRate: sr)
        e.setVolume(0)
        _ = render(e, seconds: 0.5)  // yumuşatma otursun
        e.noteOn(key: 1, note: 60, velocity: 1, instrument: .synth(.organ))
        XCTAssertLessThan(peak(render(e, seconds: 0.3)), 0.01)
    }

    func testConcurrentEventsWhileRendering() {
        let e = SynthEngine(sampleRate: sr)
        let done = expectation(description: "producer")
        DispatchQueue.global().async {
            for i in 0..<3000 {
                e.noteOn(key: Int32(i % 50), note: 36 + i % 40, velocity: 0.5, instrument: i % 3 == 0 ? .drum(.hat) : .synth(.pluck))
                if i % 2 == 0 { e.noteOff(key: Int32((i + 7) % 50)) }
                e.setPitchBend(Float(i % 100) / 50 - 1)
            }
            done.fulfill()
        }
        let a = render(e, seconds: 2)
        wait(for: [done], timeout: 10)
        XCTAssertFalse(a.contains { $0.isNaN || $0.isInfinite })
    }

    /// İsteğe bağlı: MIDICORE_DEMO_WAV ortam değişkeni verilirse kısa bir demo kaydeder (kulakla/grafikle kontrol için)
    func testWriteDemoIfRequested() throws {
        guard let path = ProcessInfo.processInfo.environment["MIDICORE_DEMO_WAV"] else { return }
        let e = SynthEngine(sampleRate: sr)
        var all: [Float] = []
        let beat = 0.25
        let pattern: [[DrumID]] = [[.kick, .hat], [.hat], [.snare, .hat], [.hat], [.kick, .hat], [.kick, .openhat], [.snare, .hat], [.clap]]
        for (i, hits) in (pattern + pattern).enumerated() {
            for (k, d) in hits.enumerated() { e.noteOn(key: Int32(i * 10 + k), note: 0, velocity: 0.9, instrument: .drum(d)) }
            if i % 4 == 0 { e.noteOn(key: 999, note: [48, 53, 55, 48][i / 4 % 4], velocity: 0.8, instrument: .synth(.epiano)) }
            all += render(e, seconds: beat)
        }
        e.noteOff(key: 999)
        all += render(e, seconds: 1)
        try writeWav(all, to: path)
    }

    func writeWav(_ x: [Float], to path: String) throws {
        var d = Data()
        func u32(_ v: UInt32) { var v = v.littleEndian; d.append(Data(bytes: &v, count: 4)) }
        func u16(_ v: UInt16) { var v = v.littleEndian; d.append(Data(bytes: &v, count: 2)) }
        d.append("RIFF".data(using: .ascii)!); u32(UInt32(36 + x.count * 2)); d.append("WAVEfmt ".data(using: .ascii)!)
        u32(16); u16(1); u16(1); u32(UInt32(sr)); u32(UInt32(sr) * 2); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(UInt32(x.count * 2))
        for s in x { u16(UInt16(bitPattern: Int16(max(-1, min(1, s)) * 32767))) }
        try d.write(to: URL(fileURLWithPath: path))
    }
}

final class ModelTests: XCTestCase {
    func testNoteNames() {
        XCTAssertEqual(Theory.name(60), "C4")
        XCTAssertEqual(Theory.name(61), "C#4")
        XCTAssertEqual(Theory.name(69, style: .solfege), "La4")
        XCTAssertEqual(Theory.name(21), "A0")
        XCTAssertTrue(Theory.isBlack(61))
        XCTAssertFalse(Theory.isBlack(64))
    }

    func testGuessRootNote() {
        XCTAssertEqual(Theory.guessRootNote(fromFileName: "piano_C4.wav"), 60)
        XCTAssertEqual(Theory.guessRootNote(fromFileName: "bass-F#2.mp3"), 42)
        XCTAssertEqual(Theory.guessRootNote(fromFileName: "guitar_A3.m4a"), 57)
        XCTAssertEqual(Theory.guessRootNote(fromFileName: "Eb3 pad.aif"), 51)
        XCTAssertEqual(Theory.guessRootNote(fromFileName: "kick 36.wav"), 36)
        XCTAssertNil(Theory.guessRootNote(fromFileName: "vocal take.wav"))
        XCTAssertNil(Theory.guessRootNote(fromFileName: "Recording.m4a"))
    }

    func testDetectStart() {
        var x = [Float](repeating: 0, count: 4410)
        x += (0..<4410).map { Float(sin(Double($0) * 0.1)) }
        let s = SampleData(samples: x, sampleRate: 44100)
        XCTAssertEqual(Theory.detectStart(s), 0.09, accuracy: 0.005)
    }

    func testPadGridPadOneBottomLeft() {
        let g = PadBank.grid(layout: .fourByFour, bank: 0, wide: false)
        XCTAssertEqual(g.count, 4)
        XCTAssertEqual(g.last!, [0, 1, 2, 3])
        XCTAssertEqual(g.first!, [12, 13, 14, 15])
        let b = PadBank.grid(layout: .fourByFour, bank: 2, wide: false)
        XCTAssertEqual(b.last!.first, 32)
        let w = PadBank.grid(layout: .fourByFour, bank: 1, wide: true)
        XCTAssertEqual(w, [Array(24..<32), Array(16..<24)])
        let big = PadBank.grid(layout: .eightByEight, bank: 0, wide: false)
        XCTAssertEqual(Set(big.flatMap { $0 }).count, 64)
        XCTAssertEqual(big[7][0], 0)    // A1 sol alt
        XCTAssertEqual(big[7][4], 16)   // B1
        XCTAssertEqual(big[0][7], 63)   // D16 sağ üst
        XCTAssertEqual(PadBank.label(17), "B2")
    }

    func testDefaultPads() {
        let p = PadBank.defaults()
        XCTAssertEqual(p.count, 64)
        XCTAssertEqual(p[0].source, .drum(.kick))
        XCTAssertEqual(p[0].midiNote, 36)
        XCTAssertEqual(p[16].source, .synth(.pluck))
    }

    func testSettingsRoundTripAndMigration() throws {
        var s = AppSettings()
        s.octave = 3
        s.instrument = .sample(UUID())
        s.pads[5].color = 9
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data), s)

        // eski/eksik kayıt: bilinmeyen alanlar varsayılan, 16 padlik kayıt 64'e tamamlanır
        let old = AppSettings.self
        var partial = AppSettings()
        partial.pads = Array(partial.pads.prefix(16))
        partial.pads[0].color = 7
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(partial)) as! [String: Any]
        json.removeValue(forKey: "padStyle")
        json["octave"] = 42
        let migrated = try JSONDecoder().decode(old, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(migrated.pads.count, 64)
        XCTAssertEqual(migrated.pads[0].color, 7)
        XCTAssertEqual(migrated.padStyle, .rubber)
        XCTAssertEqual(migrated.octave, 8)
        XCTAssertEqual(AppSettings().repeatInterval, 0.125, accuracy: 1e-9)
    }

    func testGMDrumMapping() {
        for d in DrumID.allCases where d != .snap {
            XCTAssertEqual(DrumID.fromGM(d.gmNote), d, "\(d)")
        }
    }
}
