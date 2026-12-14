import AVFoundation
import MIDICore

/// AVAudioEngine ↔ MIDICore ses motoru köprüsü ve ses oturumu yönetimi.
final class AudioController {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private(set) var synth: SynthEngine
    private var observers: [NSObjectProtocol] = []
    private var recordingMode = false
    private let filter = AVAudioUnitEQ(numberOfBands: 1)
    private let delay = AVAudioUnitDelay()
    private let reverb = AVAudioUnitReverb()

    init() {
        let session = AVAudioSession.sharedInstance()
        Self.configure(session, record: false)
        let sr = session.sampleRate > 0 ? session.sampleRate : 48000
        synth = SynthEngine(sampleRate: sr)
        attachSource()
        start()

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .ended { self?.start() }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.start()
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            self?.start()
        })
    }

    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }

    private static func configure(_ session: AVAudioSession, record: Bool) {
        do {
            if record {
                try session.setCategory(.playAndRecord, mode: .default,
                                        options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers])
            } else {
                // .playback: sessiz anahtarı açıkken de çalar; diğer müzik uygulamalarıyla birlikte çalışabilir
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
            try session.setPreferredIOBufferDuration(0.005)  // ~5 ms: düşük gecikme
            try session.setActive(true)
        } catch {
            print("Ses oturumu ayarlanamadı: \(error)")
        }
    }

    private func attachSource() {
        let format = AVAudioFormat(standardFormatWithSampleRate: synth.sampleRate, channels: 2)!
        let synth = self.synth
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let left = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let right = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
            synth.render(frames: Int(frameCount), left: left, right: right)
            return noErr
        }
        engine.attach(node)
        // efekt zinciri: kaynak → filtre → delay → reverb → mikser
        let band = filter.bands[0]
        band.filterType = .lowPass
        band.frequency = 20000
        band.bandwidth = 0.6
        band.bypass = false
        filter.globalGain = 0
        delay.wetDryMix = 0
        delay.feedback = 35
        delay.lowPassCutoff = 6000
        reverb.loadFactoryPreset(.largeHall)
        reverb.wetDryMix = 0
        for u in [filter, delay, reverb] as [AVAudioNode] { engine.attach(u) }
        engine.connect(node, to: filter, format: format)
        engine.connect(filter, to: delay, format: format)
        engine.connect(delay, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: format)
        sourceNode = node
    }

    func start() {
        guard !engine.isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try engine.start()
        } catch {
            print("Ses motoru başlatılamadı: \(error)")
        }
    }

    // MARK: Seviye ölçer (otomatik test için)

    private let meterLock = NSLock()
    private var meterPeak: Float = 0

    func startMeter() {
        start()
        reverb.removeTap(onBus: 0)
        reverb.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let self, let ch = buffer.floatChannelData else { return }
            var p: Float = 0
            for c in 0..<Int(buffer.format.channelCount) {
                for i in 0..<Int(buffer.frameLength) { p = max(p, abs(ch[c][i])) }
            }
            self.meterLock.lock(); self.meterPeak = max(self.meterPeak, p); self.meterLock.unlock()
        }
    }

    /// Son okumadan beri en yüksek seviye
    func takePeak() -> Float {
        meterLock.lock(); defer { meterLock.unlock() }
        let p = meterPeak
        meterPeak = 0
        return p
    }

    // MARK: Efektler

    /// 0 = kapalı (filtre tamamen açık), 1 = çok boğuk
    func setFilter(_ amount: Float) {
        let a = min(max(amount, 0), 1)
        // logaritmik: 20 kHz → 250 Hz
        filter.bands[0].frequency = 20000 * powf(250 / 20000, a)
        filter.bands[0].bandwidth = 0.5 + a * 0.8
    }

    func setReverb(_ amount: Float) { reverb.wetDryMix = min(max(amount, 0), 1) * 60 }

    /// Delay süresi tempoya göre (noktalı 8'lik)
    func setDelay(_ amount: Float, bpm: Double) {
        delay.delayTime = min(2, 60 / bpm * 0.75)
        delay.wetDryMix = min(max(amount, 0), 1) * 45
    }

    // MARK: Performans kaydı (çıkan sesin tamamı → .m4a)

    private var captureFile: AVAudioFile?
    private let captureLock = NSLock()

    /// Uygulamanın çaldığı her şeyi (loop'lar, padler, klavye) dosyaya yazar.
    func startCapture(to url: URL) throws {
        stopCapture()
        start()
        let mixer = engine.mainMixerNode
        let format = mixer.outputFormat(forBus: 0)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 256_000,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        captureLock.lock(); captureFile = file; captureLock.unlock()
        mixer.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.captureLock.lock()
            defer { self.captureLock.unlock() }
            try? self.captureFile?.write(from: buffer)
        }
    }

    func stopCapture() {
        engine.mainMixerNode.removeTap(onBus: 0)
        captureLock.lock(); captureFile = nil; captureLock.unlock()
    }

    /// Mikrofon kaydı için oturumu değiştir (kayıt bitince geri al)
    func setRecordingMode(_ on: Bool) {
        guard on != recordingMode else { return }
        recordingMode = on
        engine.stop()
        Self.configure(AVAudioSession.sharedInstance(), record: on)
        start()
    }
}
