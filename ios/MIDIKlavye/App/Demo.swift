#if DEBUG
import AVFoundation
import MIDICore

/// Ekran görüntüleri ve tanıtım videosu için hazır sahneler (yalnızca geliştirme sürümü).
/// `-uiScene main|looper|pad|mixer|recordings|help|trap` veya `-uiDemo YES`
@MainActor
enum Demo {
    static func run(_ s: AppState) async {
        let d = UserDefaults.standard
        func wait(_ t: Double) async { try? await Task.sleep(nanoseconds: UInt64(t * 1e9)) }
        s.audio.start()
        await wait(0.6)
        if d.bool(forKey: "uiDemo") { await video(s); return }
        let scene = d.string(forKey: "uiScene") ?? "main"
        switch scene {
        case "looper":
            s.selectKit("lofi")
            launch(s, [0, -1, 1, 0, -1, 2])
            await wait(1)
            s.setLooperBars(4)
            s.looperButton()
            hits(s, every: 0.45)
        case "pad":
            s.selectKit("house")
            launch(s, [1, 0, 1, -1, -1, -1])
            if let item = try? await makeSound(s) {
                var o = PadOverride(source: .sample(item.id), mode: .oneShot, color: 4)
                o.start = 0.06; o.end = 0.92; o.pitch = 3
                s.setOverride(o, column: 5, row: 2)
            }
            s.editingPads = true
            await wait(0.8)
            s.demoOpen = "pad:5,2"
        case "mixer":
            s.selectKit("techno")
            launch(s, [0, 1, 0, 2, 1, 0])
            s.fxFilter = 0.35; s.fxDelay = 0.5; s.fxReverb = 0.25
            s.mix[0].gain = 0.95; s.mix[2].muted = true; s.mix[4].gain = 0.5; s.mix[5].gain = 0.65
            await wait(1)
            s.demoOpen = "mixer"
        case "recordings":
            s.selectKit("reggaeton")
            for name in ["Late Night Jam", "Trap Idea #3", "Lo-fi Sketch"] {
                launch(s, [Int.random(in: 0...3), 0, 1, -1, 0, -1])
                s.toggleRecording()
                await wait(2.2)
                s.toggleRecording()
                s.stopAllLoops()
                await wait(0.3)
                if let item = s.recordings.items.first { s.recordings.rename(item, to: name) }
            }
            s.lastSavedRecording = nil
            launch(s, [2, 1, 3, 1, 2, 0])
            await wait(0.8)
            s.demoOpen = "recordings"
        case "help":
            s.demoOpen = "help"
        case "trap":
            s.selectKit("trap")
            launch(s, [2, 1, 2, 3, 0, 1])
            s.settings.metronome = false
            hits(s, every: 0.3)
        default:
            s.selectKit("boombap")
            launch(s, [1, 0, 2, 0, 3, -1])
            hits(s, every: 0.35)
        }
    }

    /// Sütun başına satır (-1 = boş)
    static func launch(_ s: AppState, _ rows: [Int]) {
        for (c, r) in rows.enumerated() where r >= 0 { s.padDown(column: c, row: r) }
    }

    /// Vuruş padlerini sürekli parlat (ekran görüntüsü canlı görünsün)
    static func hits(_ s: AppState, every t: Double) {
        Task { @MainActor in
            var k = 0
            while true {
                let pads = [(6, 0), (6, 1), (6, 2), (7, 3), (6, 1)]
                let p = pads[k % pads.count]
                s.padDown(column: p.0, row: p.1, velocity: 0.8)
                k += 1
                try? await Task.sleep(nanoseconds: UInt64(t * 1e9))
            }
        }
    }

    /// Örnek "kendi sesin": kısa bir vokal benzeri ses üretip kütüphaneye ekler
    static func makeSound(_ s: AppState) async throws -> SoundItem {
        let sr = 44100.0
        let n = Int(sr * 1.2)
        var x = [Float](repeating: 0, count: n)
        var ph = 0.0
        for i in 0..<n {
            let t = Double(i) / sr
            let f = 220 * (1 + 0.5 * (t < 0.6 ? t / 0.6 : 1 - (t - 0.6) / 0.6))
            ph += 2 * .pi * f / sr
            let env = min(1, t * 40) * exp(-t * 2.2)
            let v = sin(ph) + 0.5 * sin(2 * ph) * sin(t * 18) + 0.3 * sin(3 * ph)
            x[i] = Float(v * env * 0.35)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Vocal Chop.caf")
        try? FileManager.default.removeItem(at: url)
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: fmt.settings)
        let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n))!
        buf.frameLength = AVAudioFrameCount(n)
        x.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: n) }
        try file.write(from: buf)
        return try await s.library.importFile(url)
    }

    // MARK: Tanıtım videosu (~28 sn)

    static func video(_ s: AppState) async {
        func wait(_ t: Double) async { try? await Task.sleep(nanoseconds: UInt64(t * 1e9)) }
        s.selectKit("house")
        s.toggleRecording()           // ses için: ekran kaydıyla birleştirilir
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? String(Date().timeIntervalSince1970).write(to: docs.appendingPathComponent("demo_rec_start.txt"), atomically: true, encoding: .utf8)
        await wait(0.4)
        s.padDown(column: 0, row: 0)  // davul
        await wait(2.0)
        s.padDown(column: 2, row: 0)  // bas
        await wait(2.0)
        s.padDown(column: 3, row: 1)  // akor
        await wait(2.0)
        s.padDown(column: 1, row: 0)  // perküsyon
        await wait(1.5)
        for k in 0..<8 {              // vuruşlar
            s.padDown(column: 6, row: [1, 2, 1, 0][k % 4], velocity: 0.8)
            await wait(0.24)
        }
        s.padDown(column: 4, row: 0)  // melodi
        await wait(2.0)
        // filtre süpürme: yükseliş ve drop
        for i in 0...20 { s.fxFilter = Float(i) / 20 * 0.85; await wait(0.09) }
        s.padDown(column: 7, row: 4)  // rise
        for i in 0...10 { s.fxFilter = 0.85 * (1 - Float(i) / 10); await wait(0.04) }
        s.padDown(column: 6, row: 6)  // crash
        s.launchScene(2)              // yeni satır
        await wait(2.6)
        s.fxDelay = 0.5
        for k in 0..<6 {
            s.padDown(column: 7, row: [0, 1, 2, 3, 2, 1][k], velocity: 0.7)
            await wait(0.48)
        }
        s.fxDelay = 0
        s.padDown(column: 5, row: 1)
        await wait(3)
        s.stopAllLoops()
        await wait(2.2)
        s.toggleRecording()
        s.lastSavedRecording = nil
    }
}
#endif
