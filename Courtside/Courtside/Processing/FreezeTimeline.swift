import AVFoundation
import CoreImage

/// Inserts one silent second at the chosen frame. The same prepared still is used by preview,
/// single-clip export and reels; the filler track merely keeps AVFoundation delivering frames.
enum FreezeTimeline {
    enum Failure: LocalizedError {
        case unreadableFrame
        var errorDescription: String? { "The highlight frame could not be prepared. Try another frame." }
    }
    struct Hold: @unchecked Sendable {
        let time: Double
        let image: CIImage
        func contains(_ outputTime: Double) -> Bool {
            outputTime >= time && outputTime < time + PlayerHighlight.holdDuration
        }
        func sourceTime(_ outputTime: Double) -> Double {
            outputTime < time ? outputTime : max(time, outputTime - PlayerHighlight.holdDuration)
        }
    }
    struct Output {
        let asset: AVAsset
        let hold: Hold?
    }

    static func prepare(_ source: AVAsset, highlight: PlayerHighlight?) async throws -> Output {
        guard let highlight, highlight.isValid else { return Output(asset: source, hold: nil) }
        guard let video = try await source.loadTracks(withMediaType: .video).first else { throw SlowMoError.noVideoTrack }
        let (range, fps, transform) = try await video.load(.timeRange, .nominalFrameRate, .preferredTransform)
        guard highlight.time >= range.start.seconds, highlight.time < range.end.seconds else { return Output(asset: source, hold: nil) }
        try Task.checkCancellation()
        let generator = AVAssetImageGenerator(asset: source)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let chosen = min(highlight.time, max(range.start.seconds, range.end.seconds - 1 / Double(max(fps, 1))))
        let still = try await generator.image(at: CMTime(seconds: chosen, preferredTimescale: 60000))
        let point = min(max(still.actualTime, range.start), range.end)
        let local = point - range.start
        let holdLength = CMTime(seconds: PlayerHighlight.holdDuration, preferredTimescale: 600)
        let composition = AVMutableComposition()
        guard let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw SlowMoError.noVideoTrack }
        target.preferredTransform = transform
        let before = CMTimeRange(start: range.start, end: point)
        let after = CMTimeRange(start: point, end: range.end)
        if before.duration > .zero { try target.insertTimeRange(before, of: video, at: .zero) }
        // The compositor covers this filler with the prepared still. Use a whole source
        // second rather than stretching its last sample: Mac exports can discard that
        // terminal sample's extended duration when the hold is near the end.
        let fillerLength = CMTimeMinimum(range.duration, holdLength)
        guard fillerLength > .zero else { throw SlowMoError.noVideoTrack }
        try target.insertTimeRange(CMTimeRange(start: range.start, duration: fillerLength), of: video, at: local)
        if fillerLength < holdLength {
            target.scaleTimeRange(CMTimeRange(start: local, duration: fillerLength), toDuration: holdLength)
        }
        try target.insertTimeRange(after, of: video, at: local + holdLength)
        for audio in try await source.loadTracks(withMediaType: .audio) {
            guard let sound = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            let audioRange = try await audio.load(.timeRange)
            for (piece, destination) in [(before, CMTime.zero), (after, local + holdLength)] {
                let overlap = piece.intersection(audioRange)
                if overlap.isValid && overlap.duration > .zero {
                    try sound.insertTimeRange(overlap, of: audio, at: destination + overlap.start - piece.start)
                }
            }
        }
        try Task.checkCancellation()
        let frame = CIImage(cgImage: still.image)
        return Output(asset: composition, hold: Hold(time: local.seconds, image: try ring(on: frame, highlight: highlight)))
    }

    private static func ring(on frame: CIImage, highlight: PlayerHighlight) throws -> CIImage {
        let radius = CGFloat(highlight.radius) * frame.extent.height
        let width = max(3, frame.extent.height * 0.006)
        let padding = width * 2
        let side = Int(ceil((radius + padding) * 2))
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Failure.unreadableFrame }
        let circle = CGRect(x: padding, y: padding, width: radius * 2, height: radius * 2)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.85))
        context.setLineWidth(width * 1.7)
        context.strokeEllipse(in: circle)
        context.setStrokeColor(CGColor(red: 0.25, green: 1, blue: 0.4, alpha: 1))
        context.setLineWidth(width)
        context.strokeEllipse(in: circle)
        guard let image = context.makeImage() else { throw Failure.unreadableFrame }
        return CIImage(cgImage: image).transformed(by: CGAffineTransform(
            translationX: highlight.x * frame.extent.width - radius - padding,
            y: (1 - highlight.y) * frame.extent.height - radius - padding
        )).composited(over: frame).cropped(to: frame.extent)
    }
}
