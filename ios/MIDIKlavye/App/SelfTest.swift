#if DEBUG
import Foundation
import MIDICore

/// Geliştirme testi: `-selfTest YES` ile açılınca her özelliği gerçekten çalıştırır,
/// çıkan sesi ölçer ve sonucu Documents/selftest.txt dosyasına yazar.
@MainActor
enum SelfTest {
    static func run(_ s: AppState) async {
        var lines: [String] = []
        var fails = 0
        func check(_ name: String, _ ok: Bool, _ detail: String = "") {
            lines.append("\(ok ? "PASS" : "FAIL")  \(name)  \(detail)")
            if !ok { fails += 1 }
        }
        func wait(_ sec: Double) async { try? await Task.sleep(nanoseconds: UInt64(sec * 1e9)) }
        func level(_ sec: Double) async -> Float { _ = s.audio.takePeak(); await wait(sec); return s.audio.takePeak() }
        func f(_ v: Float) -> String { String(format: "%.3f", v) }

        s.showOnboarding = false
        s.audio.startMeter()
        s.settings.metronome = false
        s.stopAllLoops()
        s.selectKit("boombap")
        await wait(1.5)
        let silence = await level(0.5)
        check("başlangıçta sessiz", silence < 0.01, f(silence))

        // Metronom tek başına
        s.settings.metronome = true
        let met = await level(1.5)
        check("metronom tek başına tık atıyor", met > 0.03, f(met))
        s.settings.metronome = false
        await wait(3)
        let metOff = await level(0.6)
        check("metronom kapanınca susuyor", metOff < 0.01, f(metOff))

        // TAP
        s.settings.tempo = 90
        var taps: [Date] = []
        for _ in 0..<4 { taps.append(Date()); s.tapTempo(); await wait(0.5) }
        let real = 60 / (taps.last!.timeIntervalSince(taps.first!) / 3)
        check("TAP 4 dokunuşla tempoyu ayarlıyor", abs(s.settings.tempo - real) <= 2, "\(Int(s.settings.tempo)) (dokunuşlar \(Int(real)))")
        s.nudgeTempo(1)
        check("+ tempoyu 1 artırıyor", abs(s.settings.tempo - (s.settings.tempo.rounded())) < 0.01, "\(Int(s.settings.tempo))")
        s.settings.tempo = 90

        // Başlat / Durdur
        s.playStop()
        let play = await level(2.5)
        check("Başlat loop'ları çalıyor", play > 0.05 && s.anyLoopLaunched, f(play))
        s.playStop()
        await wait(3.5)
        let stop = await level(0.6)
        check("Durdur susturuyor", stop < 0.02, f(stop))

        // Her sütunun loop'u tek tek
        for c in 0..<6 {
            s.padDown(column: c, row: 0)
            let l = await level(3)
            check("sütun \(c) loop çalıyor", l > 0.02, f(l))
            s.stopColumn(c)
            await wait(3)
        }

        // Tek vuruş padleri
        for c in 6..<8 {
            for r in 0..<8 {
                s.padDown(column: c, row: r)
                let l = await level(0.6)
                s.padUp(column: c, row: r)
                check("tek vuruş pad \(c),\(r)", l > 0.02, f(l))
            }
        }

        // Mikser
        s.stopAllLoops()
        await wait(3)
        s.padDown(column: 0, row: 0)
        await wait(2.5)
        let drum = await level(2)
        s.mix[0].muted = true
        await wait(0.6)
        let muted = await level(2)
        check("mikser M (susturma) çalışıyor", drum > 0.05 && muted < 0.01, "\(f(drum)) → \(f(muted))")
        s.mix[0].muted = false
        s.mix[0].gain = 0.2
        await wait(0.6)
        let quiet = await level(2)
        check("mikser ses seviyesi kısıyor", quiet < drum * 0.6 && quiet > 0.005, "\(f(drum)) → \(f(quiet))")
        s.resetMix()

        // Efektler: reverb kuyruğu ve filtre
        s.fxReverb = 1
        await wait(1)
        s.stopAllLoops()
        await wait(0.3)
        s.padDown(column: 6, row: 0)
        await wait(0.8)
        let tail = await level(0.5)
        check("yankı (reverb) kuyruk bırakıyor", tail > 0.002, f(tail))
        s.fxReverb = 0
        s.fxFilter = 1
        s.fxDelay = 1
        s.padDown(column: 6, row: 0)
        let filt = await level(0.6)
        check("filtre + delay açıkken ses var", filt > 0.005, f(filt))
        s.fxFilter = 0; s.fxDelay = 0
        await wait(3)

        // Looper
        s.looperClear()
        s.setLooperBars(1)
        s.looperButton()
        check("looper kayda başladı", s.looperState == .recording)
        for _ in 0..<4 { s.padDown(column: 6, row: 0); await wait(0.5) }
        await wait(1.5)
        check("looper 1 ölçü sonra çalmaya geçti", s.looperState == .playing && s.looperLayers.count == 1,
              "\(s.looperState) katman \(s.looperLayers.count)")
        let loopPlay = await level(2.7)
        check("looper dokunmadan tekrar çalıyor", loopPlay > 0.05, f(loopPlay))
        s.looperUndo()
        check("geri al katmanı siliyor", s.looperLayers.isEmpty)
        s.stopAllLoops()
        s.setLooperBars(2)
        await wait(3)

        // Kayıt + video
        let before = s.recordings.items.count
        s.toggleRecording()
        s.padDown(column: 3, row: 0)
        await wait(3)
        s.padDown(column: 6, row: 1)
        await wait(1)
        s.toggleRecording()
        s.stopAllLoops()
        await wait(0.5)
        check("REC kayıt dosyası oluşturdu", s.recordings.items.count == before + 1)
        if let item = s.recordings.items.first {
            let log = PerformanceLog.load(for: item.url)
            check("kayıtta pad ışıkları var", (log?.frames.count ?? 0) > 60 && (log?.hits.count ?? 0) >= 2,
                  "kare \(log?.frames.count ?? 0) vuruş \(log?.hits.count ?? 0)")
            do {
                let url = try await VideoExporter.export(audio: item.url, log: log, title: item.name) { _ in }
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
                check("video oluşturuldu", size > 100_000, "\(size / 1000) KB")
            } catch {
                check("video oluşturuldu", false, error.localizedDescription)
            }
            s.recordings.delete(item)
        }

        // Kitler
        for kit in SoundKits.all where kit.id != SoundKits.customID {
            s.selectKit(kit.id)
            s.launchScene(0)
            let l = await level(2.5)
            check("kit \(kit.name) çalıyor (\(Int(kit.bpm)) BPM)", l > 0.05 && s.settings.tempo == kit.bpm, f(l))
            s.stopAllLoops()
            await wait(2.5)
        }
        s.selectKit(SoundKits.customID)
        s.playStop()
        let empty = await level(1)
        check("Kendi Kitim boş başlıyor", empty < 0.01, f(empty))

        // Pad'e davul atama + kit kaydet / paylaş / aç
        s.setOverride(PadOverride(source: .drum(.clap)), column: 0, row: 0)
        s.padDown(column: 0, row: 0)
        let clap = await level(0.6)
        check("boş pada atanan ses çalıyor", clap > 0.02, f(clap))
        let kitsBefore = s.userKits.count
        s.saveKitAs("Test Kit")
        check("kit farklı kaydedildi", s.userKits.count == kitsBefore + 1 && s.kitDisplayName == "Test Kit")
        do {
            let file = try s.exportKit()
            try await s.importKit(from: file)
            check("kit dosyası paylaşılıp açıldı", s.userKits.count == kitsBefore + 2)
        } catch {
            check("kit dosyası paylaşılıp açıldı", false, error.localizedDescription)
        }
        for k in s.userKits where k.name == "Test Kit" { s.deleteKit(k.id) }
        s.selectKit(SoundKits.customID)
        s.resetKitOverrides()
        s.selectKit("boombap")

        lines.insert("SONUÇ: \(fails == 0 ? "HEPSİ GEÇTİ" : "\(fails) HATA")", at: 0)
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? lines.joined(separator: "\n").write(to: docs.appendingPathComponent("selftest.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
