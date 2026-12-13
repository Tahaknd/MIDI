import AVFoundation
import MIDICore

/// AVAudioEngine ↔ MIDICore ses motoru köprüsü ve ses oturumu yönetimi.
final class AudioController {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private(set) var synth: SynthEngine
    private var observers: [NSObjectProtocol] = []
    private var recordingMode = false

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
        engine.connect(node, to: engine.mainMixerNode, format: format)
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
