import AVFoundation
import CoreImage
import ImageIO

/// A highlight reel's shape (decision 0038): wide for YouTube and organizers' sites, tall for
/// Instagram Reels and TikTok.
enum ReelFormat: String, CaseIterable, Identifiable, Sendable {
    case wide
    case tall

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wide: "16:9"
        case .tall: "9:16"
        }
    }
}

/// One clip in a reel as the composer sees it: a file, and how to show it.
struct ReelSegment: Sendable {
    /// The clip, or its slow-mo version.
    var source: URL
    /// The game label as a caption at the clip's open and close (decision 0019), or nil.
    var label: LabelStep.LabelText?
    /// 9:16, landscape clips only: the selected zoom and a fixed aim (decisions 0032 and 0048).
    var framing: VerticalFraming?
    /// 9:16, landscape clips only: the aim over the clip's own seconds, from auto-follow (decision
    /// 0033). Nil holds `framing`'s aim.
    var aimPath: AimPath?
    var playerLowerThird: PlayerLowerThird? = nil
    var playerHighlight: PlayerHighlight? = nil
}

/// Everything a reel export does (decision 0038), in the order `ReelComposer` lays it out: an
/// opening title card, the clips back to back with hard cuts, the end card, and the sound.
struct ReelPlan {
    enum Sound: Equatable, Sendable {
        /// Silent.
        case none
        /// Each clip's own sound.
        case clipAudio
        /// Each clip's own sound, with this track under it.
        case music(URL)
    }

    var segments: [ReelSegment]
    var format: ReelFormat
    /// The opening title, drawn like an end card; nil for none.
    var opening: EndCard?
    /// The closing card (decision 0037); nil for none.
    var endCard: EndCard?
    /// The SnagPlay mark on every clip (decision 0037); never on the cards.
    var watermark: Bool
    var sound: Sound
    /// Longest side of the output, or nil for full quality ("Export quality", decisions 0021 and 0037).
    var maxLongSide: CGFloat?

    /// The music's level under the clips' own sound.
    static let musicVolume: Float = 0.3
    /// The music fades to silence over this much at its end.
    static let musicFadeOut: Double = 1.5
    /// The shortest a 16:9 reel's long side gets (sources smaller than this are scaled up to it).
    static let minimumWideLongSide: CGFloat = 1280

    /// The output frame: 1080×1920 for 9:16; for 16:9, the largest source's long side (at least
    /// 1280), capped by `maxLongSide`, in even pixels.
    static func canvas(format: ReelFormat, sourceSizes: [CGSize], maxLongSide: CGFloat?) -> CGSize {
        if format == .tall { return ExportFormat.verticalRenderSize }
        let largest = sourceSizes.map { max($0.width, $0.height) }.max() ?? ExportPlan.cappedLongSide
        let width = min(max(largest, minimumWideLongSide), maxLongSide ?? .greatestFiniteMagnitude)
        let even = { (value: CGFloat) in max(2, (value / 2).rounded() * 2) }
        return CGSize(width: even(width), height: even(width * 9 / 16))
    }
}

enum ReelError: LocalizedError {
    case noClips
    case musicUnreadable

    var errorDescription: String? {
        switch self {
        case .noClips: "None of the clips in this reel are on this phone anymore."
        case .musicUnreadable: "The music file couldn't be read. Pick another, or choose Clip audio only."
        }
    }
}

/// Lays a `ReelPlan` out for `ClipExtractor.exportReel`: one composition with the clips in order,
/// a video composition that places and draws each frame, and the audio mix for music. It reuses the
/// single-clip pieces rather than copying them: `EndCardTimeline.appendCard` makes room for the
/// cards and `EndCardStep` draws them; `LabelStep` and `WatermarkStep` are prepared per clip and
/// timed by its own length; `VerticalFraming`, `AimPath` and `ExportComposer`'s layout place it.
enum ReelComposer {
    struct Output {
        let asset: AVAsset
        let videoComposition: AVVideoComposition
        let audioMix: AVAudioMix?
        /// The whole reel, cards included.
        let duration: Double
    }

    /// A clip as placed in the reel.
    private struct Piece: @unchecked Sendable {
        let start: Double
        let orientation: CGImagePropertyOrientation
        let videoSize: CGSize
        let foreground: CGRect
        let background: CGRect?
        /// Set when the aim moves during the clip (9:16).
        let motion: AimMotion?
        let hold: FreezeTimeline.Hold?
        /// Prepared for the clip's own length; drawn with seconds into the clip.
        let steps: [ExportFrameStep]
    }

    private struct Loaded {
        /// Held so its tracks stay readable until the export is built.
        let asset: AVAsset
        let hold: FreezeTimeline.Hold?
        let cardSource: AVURLAsset
        let cardFiller: AVAssetTrack
        let segment: ReelSegment
        let video: AVAssetTrack
        let audio: AVAssetTrack?
        let range: CMTimeRange
        let orientation: CGImagePropertyOrientation
        let videoSize: CGSize
        let frameRate: Float
    }

    static func build(_ plan: ReelPlan) async throws -> Output {
        var loaded: [Loaded] = []
        for segment in plan.segments {
            let original = AVURLAsset(url: segment.source)
            let prepared = try await FreezeTimeline.prepare(original, highlight: segment.playerHighlight)
            let asset = prepared.asset
            guard let video = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let (naturalSize, transform, frameRate, range) = try await video.load(.naturalSize, .preferredTransform, .nominalFrameRate, .timeRange)
            guard range.duration.seconds > 0 else { continue }
            guard let filler = try await original.loadTracks(withMediaType: .video).first else { throw SlowMoError.noVideoTrack }
            let orientation = ExportComposer.orientation(of: transform)
            loaded.append(Loaded(
                asset: asset, hold: prepared.hold, cardSource: original, cardFiller: filler, segment: segment, video: video, audio: try await asset.loadTracks(withMediaType: .audio).first, range: range,
                orientation: orientation, videoSize: ExportComposer.displaySize(naturalSize: naturalSize, orientation: orientation),
                frameRate: frameRate
            ))
        }
        guard let first = loaded.first else { throw ReelError.noClips }

        let composition = AVMutableComposition()
        // One video track: each clip's frames arrive as stored and are turned upright per clip, so
        // portrait and landscape clips can share it.
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw SlowMoError.noVideoTrack }
        let clipAudio = plan.sound == .none
            ? nil
            : composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let card = CMTime(seconds: EndCard.duration, preferredTimescale: 600)

        var cursor = CMTime.zero
        if plan.opening != nil {
            // Timeline step: room for the title, filled from the first clip and drawn over completely.
            try await EndCardTimeline.appendCard(to: videoTrack, filler: first.cardFiller, contentEnd: .zero)
            clipAudio?.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: card))
            cursor = card
        }
        var starts: [Double] = []
        for clip in loaded {
            starts.append(cursor.seconds)
            try videoTrack.insertTimeRange(clip.range, of: clip.video, at: cursor)
            if let clipAudio {
                if let audio = clip.audio, let range = try await audioRange(audio, matching: clip.range) {
                    try clipAudio.insertTimeRange(range, of: audio, at: cursor)
                    // A clip whose sound stops early stays silent to its end, so the next one lines up.
                    if range.duration < clip.range.duration {
                        clipAudio.insertEmptyTimeRange(CMTimeRange(start: cursor + range.duration, duration: clip.range.duration - range.duration))
                    }
                } else {
                    clipAudio.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: clip.range.duration))
                }
            }
            cursor = cursor + clip.range.duration
        }
        let contentEnd = cursor
        if plan.endCard != nil {
            try await EndCardTimeline.appendCard(to: videoTrack, filler: first.cardFiller, contentEnd: contentEnd)
            cursor = cursor + card
        }
        let total = cursor
        if let clipAudio, clipAudio.segments.allSatisfy(\.isEmpty) {
            // No clip had sound: no silent track.
            composition.removeTrack(clipAudio)
        }
        let audioMix = try await addMusic(plan.sound, to: composition, length: total)

        let canvas = ReelPlan.canvas(format: plan.format, sourceSizes: loaded.map(\.videoSize), maxLongSide: plan.maxLongSide)
        let pieces = zip(loaded, starts).map { piece(for: $0.0, start: $0.1, canvas: canvas, plan: plan) }
        let opening = plan.opening.flatMap { EndCardStep(card: $0, canvas: canvas, start: 0, end: card.seconds) }
        let closing = plan.endCard.flatMap { EndCardStep(card: $0, canvas: canvas, start: contentEnd.seconds) }
        let canvasRect = CGRect(origin: .zero, size: canvas)

        let videoComposition = try await AVMutableVideoComposition.videoComposition(with: composition) { request in
            let time = request.compositionTime.seconds
            for step in [opening, closing].compactMap({ $0 }) where step.covers(time) {
                request.finish(with: step.apply(canvas: canvasRect, time: time), context: nil)
                return
            }
            guard let piece = pieces.last(where: { time >= $0.start - 0.0005 }) ?? pieces.first else {
                request.finish(with: request.sourceImage, context: nil)
                return
            }
            let local = max(0, time - piece.start)
            let frame = piece.hold.flatMap { $0.contains(local) ? $0.image : nil }
                ?? upright(request.sourceImage, orientation: piece.orientation)
            let sourceTime = piece.hold?.sourceTime(local) ?? local
            let placed = piece.motion.map { $0.framing(at: sourceTime).foreground(videoSize: piece.videoSize, canvas: canvas) } ?? piece.foreground
            var output = ExportComposer.place(frame, in: placed)
            if let background = piece.background {
                output = output.composited(over: ExportComposer.blurredBackground(frame, in: background, canvas: canvasRect))
            }
            output = output.cropped(to: canvasRect)
            for step in piece.steps {
                output = step.apply(to: output, canvas: canvasRect, time: local).cropped(to: canvasRect)
            }
            request.finish(with: output, context: nil)
        }
        videoComposition.renderSize = canvas
        // The fastest clip's rate (60 fps footage stays smooth), at most 60.
        let fps = min(60, loaded.map(\.frameRate).max().map { $0 > 0 ? $0 : 30 } ?? 30)
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps.rounded()))
        return Output(asset: composition, videoComposition: videoComposition, audioMix: audioMix, duration: total.seconds)
    }

    // MARK: Layout

    /// Where a clip goes in the frame. 9:16: landscape clips zoomed and aimed (decisions 0024 and
    /// 0028), portrait clips fitted, as a single clip's Vertical does. 16:9: every clip fitted, over a
    /// blur where it doesn't fill the frame (a portrait clip).
    private static func piece(for clip: Loaded, start: Double, canvas: CGSize, plan: ReelPlan) -> Piece {
        var foreground = VerticalLayout.foreground(videoSize: clip.videoSize, canvas: canvas)
        var motion: AimMotion?
        if plan.format == .tall, let framing = clip.segment.framing, VerticalFraming.applies(to: clip.videoSize) {
            foreground = framing.foreground(videoSize: clip.videoSize, canvas: canvas)
            motion = clip.segment.aimPath?.motion(zoom: framing.zoom, videoSize: clip.videoSize, canvas: canvas)
        }
        let covers = foreground.minX <= 0.5 && foreground.minY <= 0.5
            && foreground.maxX >= canvas.width - 0.5 && foreground.maxY >= canvas.height - 0.5
        let duration = clip.range.duration.seconds
        let steps: [ExportFrameStep] = (clip.segment.label.map { [LabelStep(label: $0)] } ?? [])
            + (plan.watermark ? [WatermarkStep()] : [])
            + (clip.segment.playerLowerThird.map { [PlayerLowerThirdStep(player: $0)] } ?? [])
        return Piece(
            start: start, orientation: clip.orientation, videoSize: clip.videoSize, foreground: foreground,
            background: covers ? nil : VerticalLayout.background(videoSize: clip.videoSize, canvas: canvas),
            motion: motion, hold: clip.hold,
            steps: steps.map { $0.prepared(canvas: canvas, duration: duration) }
        )
    }

    /// A frame as stored, turned upright with its own clip's rotation and moved to the origin. The
    /// reel's track has no rotation of its own (its clips may differ), so nothing is applied before.
    private static func upright(_ image: CIImage, orientation: CGImagePropertyOrientation) -> CIImage {
        let oriented = orientation == .up ? image : image.oriented(orientation)
        return oriented.transformed(by: CGAffineTransform(translationX: -oriented.extent.minX, y: -oriented.extent.minY))
    }

    // MARK: Sound

    /// The part of `audio` that lines up with the clip's video, or nil when they don't overlap.
    private static func audioRange(_ audio: AVAssetTrack, matching video: CMTimeRange) async throws -> CMTimeRange? {
        let range = try await audio.load(.timeRange).intersection(video)
        return range.duration > .zero ? range : nil
    }

    /// Adds the music under the clips: from its start, cut to the reel's length, at `musicVolume`,
    /// fading out over its last `musicFadeOut` seconds. Nil when there's no music.
    private static func addMusic(_ sound: ReelPlan.Sound, to composition: AVMutableComposition, length: CMTime) async throws -> AVAudioMix? {
        guard case .music(let url) = sound else { return nil }
        // Held until the track is inserted: a track whose asset is gone can't be read.
        let asset = AVURLAsset(url: url)
        guard let source = try? await asset.loadTracks(withMediaType: .audio).first,
              let range = try? await source.load(.timeRange), range.duration > .zero,
              let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ReelError.musicUnreadable }
        let piece = CMTimeMinimum(range.duration, length)
        try track.insertTimeRange(CMTimeRange(start: range.start, duration: piece), of: source, at: .zero)
        let parameters = AVMutableAudioMixInputParameters(track: track)
        let fade = CMTimeMinimum(CMTime(seconds: ReelPlan.musicFadeOut, preferredTimescale: 600), piece)
        parameters.setVolume(ReelPlan.musicVolume, at: .zero)
        parameters.setVolumeRamp(fromStartVolume: ReelPlan.musicVolume, toEndVolume: 0,
                                 timeRange: CMTimeRange(start: piece - fade, duration: fade))
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        return mix
    }
}
