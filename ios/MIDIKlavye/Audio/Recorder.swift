import AVFoundation

/// Mikrofonla ses kaydı (AAC .m4a)
@MainActor
final class Recorder: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    private var recorder: AVAudioRecorder?
    private var timer: Timer?

    func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
    }

    func start(audio: AudioController) async -> Bool {
        guard !isRecording, await requestPermission() else { return false }
        audio.setRecordingMode(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        guard let rec = try? AVAudioRecorder(url: url, settings: settings), rec.record() else {
            audio.setRecordingMode(false)
            return false
        }
        recorder = rec
        isRecording = true
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.elapsed = self?.recorder?.currentTime ?? 0 }
        }
        return true
    }

    func stop(audio: AudioController) -> URL? {
        guard let rec = recorder else { return nil }
        rec.stop()
        timer?.invalidate()
        timer = nil
        recorder = nil
        isRecording = false
        audio.setRecordingMode(false)
        return rec.url
    }
}
