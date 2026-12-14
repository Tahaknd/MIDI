import AVFoundation
import UIKit

/// Kaydı (ses + pad ışıkları) dikey bir videoya çevirir: TikTok / Reels / Shorts için 1080×1920.
enum VideoExporter {
    enum Failure: LocalizedError {
        case writer
        var errorDescription: String? { String(localized: "The video could not be created.") }
    }

    static let size = CGSize(width: 1080, height: 1920)
    static let fps: Int32 = 30

    static func export(audio: URL, log: PerformanceLog?, title: String,
                       progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let asset = AVURLAsset(url: audio)
        let duration = try await asset.load(.duration).seconds
        let tmp = FileManager.default.temporaryDirectory
        let silent = tmp.appendingPathComponent("video-\(UUID().uuidString).mov")
        let safe = title.replacingOccurrences(of: "/", with: "-")
        let out = tmp.appendingPathComponent("\(safe).mp4")
        try? FileManager.default.removeItem(at: out)

        try await renderFrames(to: silent, duration: duration, log: log, title: title) { progress($0 * 0.92) }
        defer { try? FileManager.default.removeItem(at: silent) }

        // görüntü + sesi birleştir
        let comp = AVMutableComposition()
        let video = AVURLAsset(url: silent)
        guard let vSrc = try await video.loadTracks(withMediaType: .video).first,
              let aSrc = try await asset.loadTracks(withMediaType: .audio).first,
              let vDst = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let aDst = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw Failure.writer }
        let range = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        try vDst.insertTimeRange(range, of: vSrc, at: .zero)
        try aDst.insertTimeRange(range, of: aSrc, at: .zero)
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else { throw Failure.writer }
        session.outputURL = out
        session.outputFileType = .mp4
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { c.resume() }
        }
        guard session.status == .completed else { throw session.error ?? Failure.writer }
        progress(1)
        return out
    }

    // MARK: Kareler

    private static func renderFrames(to url: URL, duration: Double, log: PerformanceLog?, title: String,
                                     progress: (Double) -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        guard writer.canAdd(input) else { throw Failure.writer }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.writer }
        writer.startSession(atSourceTime: .zero)

        let painter = FramePainter(log: log, title: title, duration: duration)
        let total = max(1, Int((duration * Double(fps)).rounded(.up)))
        for i in 0..<total {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            guard let pool = adaptor.pixelBufferPool else { throw writer.error ?? Failure.writer }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
            guard let buffer = pb else { throw Failure.writer }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                   bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                painter.draw(in: ctx, t: Double(i) / Double(fps))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
            if i % 15 == 0 { progress(Double(i) / Double(total)) }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.writer }
    }
}

/// Bir videonun tek karesini çizer
private struct FramePainter {
    let log: PerformanceLog?
    let title: String
    let duration: Double
    let colors: [UIColor] = (0..<8).map { PadColors.column($0) }
    let size = VideoExporter.size
    /// Vuruş zamanları: pad başına sıralı
    let hitTimes: [[Double]]

    init(log: PerformanceLog?, title: String, duration: Double) {
        self.log = log
        self.title = title
        self.duration = duration
        var h = Array(repeating: [Double](), count: 64)
        for hit in log?.hits ?? [] where (0..<8).contains(hit.column) && (0..<8).contains(hit.row) {
            h[hit.row * 8 + hit.column].append(hit.t)
        }
        hitTimes = h
    }

    func draw(in ctx: CGContext, t: Double) {
        // UIKit koordinatları (sol üst köşe)
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }

        let frame = log?.frame(at: t)
        let beat = frame?.beat ?? t * (log?.tempo ?? 100) / 15
        let running = frame?.running ?? false
        let beatPhase = beat.truncatingRemainder(dividingBy: 4) / 4   // çeyrek nota içinde 0…1
        let pulse = running ? CGFloat(exp(-beatPhase * 5)) : 0

        // arka plan
        let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                            colors: [UIColor(hex: 0x1A1C24).cgColor, UIColor(hex: 0x050507).cgColor] as CFArray,
                            locations: [0, 1])!
        ctx.drawRadialGradient(bg, startCenter: CGPoint(x: size.width / 2, y: 960), startRadius: 0,
                               endCenter: CGPoint(x: size.width / 2, y: 960), endRadius: 1300, options: .drawsAfterEndLocation)

        // başlık
        drawText("MIDI KLAVYE", at: CGPoint(x: size.width / 2, y: 190), size: 64, weight: .black, color: .white, kern: 8)
        let sub = [log?.kitName ?? title, log.map { "\(Int($0.tempo)) BPM" }].compactMap { $0 }.joined(separator: "  ·  ")
        drawText(sub, at: CGPoint(x: size.width / 2, y: 280), size: 38, weight: .bold, color: UIColor.white.withAlphaComponent(0.6))

        // gövde
        let gridSide: CGFloat = 960
        let origin = CGPoint(x: (size.width - gridSide) / 2, y: 470)
        let body = UIBezierPath(roundedRect: CGRect(x: origin.x - 30, y: origin.y - 30, width: gridSide + 60, height: gridSide + 60),
                                cornerRadius: 48)
        UIColor(hex: 0x111216).setFill()
        body.fill()
        UIColor.white.withAlphaComponent(0.08).setStroke()
        body.lineWidth = 2
        body.stroke()

        let faces = log?.faces(at: t) ?? []
        let pitch = gridSide / 8
        let pad = pitch * 0.86
        for r in 0..<8 {
            for c in 0..<8 {
                let i = r * 8 + c
                let face = i < faces.count ? faces[i] : nil
                let color = colors[(face?.color ?? c) % 8]
                let empty = face?.empty ?? false
                var level: CGFloat = empty ? 0.05 : 0.22
                if frame?.sounding[safe: c] == r { level = 0.72 + 0.28 * pulse }
                if let last = hitTimes[i].last(where: { $0 <= t }) {
                    let flash = CGFloat(exp(-(t - last) * 7))
                    level = max(level, 0.35 + 0.65 * flash)
                }
                let rect = CGRect(x: origin.x + CGFloat(c) * pitch + (pitch - pad) / 2,
                                  y: origin.y + CGFloat(r) * pitch + (pitch - pad) / 2, width: pad, height: pad)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: pad * 0.16)
                ctx.saveGState()
                if level > 0.5 {
                    ctx.setShadow(offset: .zero, blur: 40 * level, color: color.withAlphaComponent(level).cgColor)
                }
                color.withAlphaComponent(level).setFill()
                path.fill()
                ctx.restoreGState()
                if level > 0.85 {
                    // sıcak beyaz merkez
                    let inner = rect.insetBy(dx: pad * 0.28, dy: pad * 0.28)
                    UIColor.white.withAlphaComponent((level - 0.85) * 3).setFill()
                    UIBezierPath(roundedRect: inner, cornerRadius: pad * 0.1).fill()
                }
            }
        }

        // ritim noktaları
        let dotsY = origin.y + gridSide + 110
        for k in 0..<4 {
            let on = running && Int(beat / 4) % 4 == k
            let x = size.width / 2 + CGFloat(k - 2) * 60 + 30
            (on ? UIColor(hex: 0x2FE6F0) : UIColor.white.withAlphaComponent(0.15)).setFill()
            UIBezierPath(ovalIn: CGRect(x: x - 12, y: dotsY - 12, width: 24, height: 24)).fill()
        }

        // ilerleme
        let barY: CGFloat = 1700
        let barW: CGFloat = 840
        let barX = (size.width - barW) / 2
        UIColor.white.withAlphaComponent(0.12).setFill()
        UIBezierPath(roundedRect: CGRect(x: barX, y: barY, width: barW, height: 10), cornerRadius: 5).fill()
        UIColor(hex: 0x2FE6F0).setFill()
        let p = CGFloat(min(1, t / max(duration, 0.01)))
        UIBezierPath(roundedRect: CGRect(x: barX, y: barY, width: barW * p, height: 10), cornerRadius: 5).fill()
        drawText(Self.time(t), at: CGPoint(x: barX + 40, y: barY + 50), size: 30, weight: .semibold,
                 color: UIColor.white.withAlphaComponent(0.6))
        drawText(Self.time(duration), at: CGPoint(x: barX + barW - 40, y: barY + 50), size: 30, weight: .semibold,
                 color: UIColor.white.withAlphaComponent(0.6))
        drawText(String(localized: "Made with MIDI Klavye"), at: CGPoint(x: size.width / 2, y: 1830), size: 30, weight: .bold,
                 color: UIColor.white.withAlphaComponent(0.45))
    }

    private func drawText(_ s: String, at center: CGPoint, size: CGFloat, weight: UIFont.Weight, color: UIColor, kern: CGFloat = 0) {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        let rounded = font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? font
        let attrs: [NSAttributedString.Key: Any] = [.font: rounded, .foregroundColor: color, .kern: kern]
        let str = NSAttributedString(string: s, attributes: attrs)
        let b = str.size()
        str.draw(at: CGPoint(x: center.x - b.width / 2, y: center.y - b.height / 2))
    }

    static func time(_ t: Double) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
