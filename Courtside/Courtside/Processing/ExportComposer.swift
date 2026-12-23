import AVFoundation
import CoreImage
import ImageIO

/// Turns an `ExportPlan` into what `ClipExtractor` exports: the asset and, when frames change,
/// an `AVMutableVideoComposition` that draws each one with Core Image.
enum ExportComposer {
    /// Blur for the vertical background, in output pixels.
    static let backgroundBlurRadius: Double = 36
    /// Slightly darker background, so the sharp video in front reads as the subject.
    static let backgroundBrightness: Double = -0.08

    struct Output {
        let asset: AVAsset
        /// Nil when frames pass through unchanged.
        let videoComposition: AVVideoComposition?
    }

    static func build(_ plan: ExportPlan) async throws -> Output {
        let original = AVURLAsset(url: plan.source)
        let prepared = try await FreezeTimeline.prepare(original, highlight: plan.playerHighlight)
        let source = prepared.asset
        guard plan.format == .vertical || !plan.frameSteps.isEmpty || plan.endCard != nil || prepared.hold != nil else {
            return Output(asset: source, videoComposition: nil)
        }
        // The content's own length: labels and the mark are timed by it, and the end card starts there.
        let duration = try await source.load(.duration).seconds
        // Timeline step: the end card adds its seconds after the content (decision 0037).
        let asset: AVAsset = plan.endCard == nil ? source : try await EndCardTimeline.extended(source, cardSource: original)
        guard let track = try await source.loadTracks(withMediaType: .video).first else {
            throw SlowMoError.noVideoTrack
        }
        let (naturalSize, transform, frameRate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let orientation = orientation(of: transform)
        let videoSize = displaySize(naturalSize: naturalSize, orientation: orientation)

        let canvas: CGSize = plan.format == .vertical
            ? ExportFormat.verticalRenderSize
            : ExportPlan.cappedSize(videoSize, maxLongSide: plan.maxLongSide)
        let foreground: CGRect
        // Set when the aim moves during the clip (decision 0028): the foreground is placed per frame.
        var motion: AimMotion?
        if plan.format == .vertical {
            // Zoomed and aimed for landscape clips; portrait clips (and zoom 0) as before.
            if let framing = plan.verticalFraming, VerticalFraming.applies(to: videoSize) {
                foreground = framing.foreground(videoSize: videoSize, canvas: canvas)
                motion = plan.aimPath?.motion(zoom: framing.zoom, videoSize: videoSize, canvas: canvas)
            } else {
                foreground = VerticalLayout.foreground(videoSize: videoSize, canvas: canvas)
            }
        } else {
            foreground = CGRect(origin: .zero, size: canvas)
        }
        // The blur fills whatever the video leaves uncovered; a frame the video fills skips it. A
        // moving aim stays inside the video, so whether it covers depends on the zoom alone.
        let covers = foreground.minX <= 0.5 && foreground.minY <= 0.5
            && foreground.maxX >= canvas.width - 0.5 && foreground.maxY >= canvas.height - 0.5
        let background: CGRect? = plan.format == .vertical && !covers
            ? VerticalLayout.background(videoSize: videoSize, canvas: canvas)
            : nil
        // Steps are timed by the content's own length: a trimmed or slow-mo clip gets its closing
        // label at its real end, before any end card.
        let steps = plan.frameSteps.map { $0.prepared(canvas: canvas, duration: duration) }
        let card = plan.endCard.flatMap { EndCardStep(card: $0, canvas: canvas, start: duration) }
        let canvasRect = CGRect(origin: .zero, size: canvas)
        let aim = motion

        let composition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
            let time = request.compositionTime.seconds
            if let card, card.covers(time) {
                request.finish(with: card.apply(canvas: canvasRect, time: time), context: nil)
                return
            }
            let frame = prepared.hold.flatMap { $0.contains(time) ? $0.image : nil }
                ?? upright(request.sourceImage, orientation: orientation, videoSize: videoSize)
            let sourceTime = prepared.hold?.sourceTime(time) ?? time
            let placed = aim.map { $0.framing(at: sourceTime).foreground(videoSize: videoSize, canvas: canvas) } ?? foreground
            var output = place(frame, in: placed)
            if let background {
                output = output.composited(over: blurredBackground(frame, in: background, canvas: canvasRect))
            }
            output = output.cropped(to: canvasRect)
            for step in steps {
                output = step.apply(to: output, canvas: canvasRect, time: time).cropped(to: canvasRect)
            }
            request.finish(with: output, context: nil)
        }
        composition.renderSize = canvas
        let fps = frameRate > 0 ? frameRate : 30
        composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps.rounded()))
        return Output(asset: asset, videoComposition: composition)
    }

    // MARK: Orientation

    /// The track's rotation as an image orientation. Phones filming upright store a 90° turn.
    static func orientation(of transform: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (transform.a.rounded(), transform.b.rounded(), transform.c.rounded(), transform.d.rounded()) {
        case (0, 1, -1, 0): .right
        case (0, -1, 1, 0): .left
        case (-1, 0, 0, -1): .down
        default: .up
        }
    }

    static func displaySize(naturalSize: CGSize, orientation: CGImagePropertyOrientation) -> CGSize {
        switch orientation {
        case .left, .right, .leftMirrored, .rightMirrored:
            CGSize(width: abs(naturalSize.height), height: abs(naturalSize.width))
        default:
            CGSize(width: abs(naturalSize.width), height: abs(naturalSize.height))
        }
    }

    /// Frames as the video is meant to be watched, origin at zero. AVFoundation hands the filter
    /// frames with the track's rotation already applied (checked by test for 0°, ±90° and 180°);
    /// the shape check only guards against a quarter turn arriving unapplied.
    static func upright(_ image: CIImage, orientation: CGImagePropertyOrientation, videoSize: CGSize) -> CIImage {
        let stored = image.extent.size
        let hasStoredShape = abs(stored.width - videoSize.width) >= 1 || abs(stored.height - videoSize.height) >= 1
        let isQuarterTurn = [.left, .right, .leftMirrored, .rightMirrored].contains(orientation)
        let oriented = isQuarterTurn && hasStoredShape ? image.oriented(orientation) : image
        return oriented.transformed(by: CGAffineTransform(translationX: -oriented.extent.minX, y: -oriented.extent.minY))
    }

    // MARK: Layout

    static func place(_ image: CIImage, in rect: CGRect) -> CIImage {
        let scale = CGAffineTransform(scaleX: rect.width / max(image.extent.width, 1), y: rect.height / max(image.extent.height, 1))
        return image.transformed(by: scale.concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }

    static func blurredBackground(_ image: CIImage, in rect: CGRect, canvas: CGRect) -> CIImage {
        place(image, in: rect)
            // Extend the edges so the blur doesn't fade to transparent at the borders.
            .clampedToExtent()
            .applyingGaussianBlur(sigma: backgroundBlurRadius)
            .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: backgroundBrightness])
            .cropped(to: canvas)
    }
}
