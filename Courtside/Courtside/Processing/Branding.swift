import AVFoundation
import CoreImage
import CoreText
import ImageIO
import UIKit

// Organizer branding on exported videos (decision 0037): the SnagPlay mark drawn on every frame,
// and an optional end card appended to the timeline. Both are steps in the one export path
// (`ExportPlan` → `ExportComposer` → `ClipExtractor.exportForSharing`). A reel can reuse them:
// `WatermarkStep` on each clip (or once over the whole reel), and `EndCardTimeline.appendCard`
// once after the last clip, drawn by `EndCardStep`.

/// Placeholder copy for the mark and the cards, in one place until the name and wording are final.
enum BrandingCopy {
    /// The mark in the corner of exported videos.
    static var watermark: String { AppInfo.name }
    /// Small line under an organizer's card.
    static var madeWith: String { "Made with \(AppInfo.name)" }
    /// The SnagPlay card: the name, then this line.
    static let snagPlayTagline = "Basketball highlights, made in the stands"
    /// The SnagPlay card's background.
    static let snagPlayBackground = BrandColor(red: 0.07, green: 0.07, blue: 0.08)

    /// "label", "label and mark", "label, mark and end card" (no serial comma, as elsewhere in the app).
    static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
    }
}

/// Whether the SnagPlay mark is on exports, and the remembered end card.
enum BrandingSettings {
    static let watermarkKey = "snagPlayMarkOnExports"
    static let endCardKey = "lastEndCardChoice"

    /// The one place that decides whether exports carry the SnagPlay mark. Today it's the Settings
    /// toggle (default On); a paid plan would decide it here.
    static func showsWatermark(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: watermarkKey) as? Bool ?? true
    }

    /// The end card picked last time, as stored; resolve it against today's organizers with `EndCardOption.resolve`.
    static func lastEndCard(defaults: UserDefaults = .standard) -> EndCardChoice {
        defaults.string(forKey: endCardKey).flatMap(EndCardChoice.init(rawValue:)) ?? .none
    }

    static func rememberEndCard(_ choice: EndCardChoice, defaults: UserDefaults = .standard) {
        defaults.set(choice.rawValue, forKey: endCardKey)
    }
}

// MARK: End card choice

/// The "End card" picker's value: None, SnagPlay, or an organizer by id.
enum EndCardChoice: Hashable, Sendable {
    case none
    case snagPlay
    case organizer(UUID)

    init?(rawValue: String) {
        switch rawValue {
        case "none": self = .none
        case "snagPlay": self = .snagPlay
        default:
            guard let id = UUID(uuidString: rawValue) else { return nil }
            self = .organizer(id)
        }
    }

    var rawValue: String {
        switch self {
        case .none: "none"
        case .snagPlay: "snagPlay"
        case .organizer(let id): id.uuidString
        }
    }
}

/// One row of the picker.
struct EndCardOption: Identifiable, Hashable {
    let choice: EndCardChoice
    let title: String
    let card: EndCard?

    var id: String { choice.rawValue }

    static let none = EndCardOption(choice: .none, title: "None", card: nil)
    static var snagPlay: EndCardOption { EndCardOption(choice: .snagPlay, title: AppInfo.name, card: .snagPlay) }

    /// None, SnagPlay, then each organizer by name.
    @MainActor static func all(organizers: [Organizer]) -> [EndCardOption] {
        [.none, .snagPlay] + organizers.map { EndCardOption(choice: .organizer($0.id), title: $0.name, card: $0.card) }
    }

    /// `choice` among `options`; an organizer that's been deleted falls back to None.
    static func resolve(_ choice: EndCardChoice, in options: [EndCardOption]) -> EndCardOption {
        options.first { $0.choice == choice } ?? .none
    }
}

// MARK: Watermark

/// Where the SnagPlay mark goes and how big it is, from the output frame. Pure geometry, origin
/// bottom-left as in Core Image.
struct WatermarkPlacement: Equatable {
    let fontSize: CGFloat
    /// Space between the canvas edge (or the label) and the mark.
    let inset: CGFloat
    let isTall: Bool
    let canvas: CGSize

    init(canvas: CGSize) {
        let unit = min(canvas.width, canvas.height)
        self.canvas = canvas
        fontSize = unit * 0.03
        inset = unit * 0.012
        isTall = canvas.height > canvas.width
    }

    /// The tallest a two-line game label box can be (decision 0019), so the mark clears it.
    static func labelBoxMaxHeight(_ label: LabelPlacement) -> CGFloat {
        let lines = (label.titleSize + label.detailSize) * 1.25
        return ceil(lines + label.lineGap + label.padding.height * 2)
    }

    /// The mark's frame for a mark image of `size`.
    /// - Wide frames: lower right inside the label's 5 % margin. The label is lower left and ends
    ///   by 75 % across, so the two never meet.
    /// - Tall (9:16) frames: lower left, inside the label's safe area (6 % from the left, above the
    ///   bottom 22 % where Instagram and TikTok put captions, left of their buttons), stacked just
    ///   above where the label box can reach, so they never overlap either.
    func frame(for size: CGSize) -> CGRect {
        let label = LabelPlacement(canvas: canvas)
        // Whole pixels, so the text stays crisp; always rounded inward.
        if isTall {
            let y = label.origin.y + Self.labelBoxMaxHeight(label) + inset
            return CGRect(origin: CGPoint(x: label.origin.x.rounded(.up), y: y.rounded(.up)), size: size)
        }
        let x = (canvas.width * 0.95 - size.width).rounded(.down)
        return CGRect(origin: CGPoint(x: x, y: (canvas.height * 0.05).rounded(.up)), size: size)
    }
}

/// The SnagPlay mark: the app's name as small semi-transparent text over every frame of the clip.
struct WatermarkStep: ExportFrameStep {
    static let textOpacity: CGFloat = 0.72

    func prepared(canvas: CGSize, duration: Double) -> ExportFrameStep {
        guard let image = Self.image(canvas: canvas) else { return self }
        return TimedOverlay(image: image, windows: [OverlayWindow(start: 0, end: duration)], fade: 0)
    }

    /// Only drawn once prepared.
    func apply(to image: CIImage, canvas: CGRect, time: Double) -> CIImage { image }

    /// The mark drawn and placed on `canvas`.
    static func image(canvas: CGSize) -> CIImage? {
        let placement = WatermarkPlacement(canvas: canvas)
        let font = UIFont.systemFont(ofSize: placement.fontSize, weight: .semibold)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: BrandingCopy.watermark, attributes: [
            .font: font, .foregroundColor: UIColor(white: 1, alpha: textOpacity), .kern: placement.fontSize * 0.02,
        ]))
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        // Room for the shadow around the text.
        let pad = ceil(placement.fontSize * 0.25)
        let size = CGSize(width: ceil(width) + pad * 2, height: ceil(ascent + descent) + pad * 2)
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        // A soft dark shadow keeps the white text readable on a bright court.
        context.setShadow(offset: .zero, blur: placement.fontSize * 0.18, color: UIColor(white: 0, alpha: 0.45).cgColor)
        context.textPosition = CGPoint(x: pad, y: pad + descent)
        CTLineDraw(line, context)
        guard let image = context.makeImage() else { return nil }
        let frame = placement.frame(for: size)
        return CIImage(cgImage: image).transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY))
    }
}

// MARK: End card

/// What the closing card shows.
enum EndCard: Hashable, Sendable {
    /// The app's own card: the name and a line.
    case snagPlay
    case organizer(OrganizerCard)

    struct OrganizerCard: Hashable, Sendable {
        var name: String
        var tagline: String?
        var website: String?
        var accent: BrandColor
        /// The logo's copy in app storage; a new logo gets a new file name, so cached exports notice.
        var logo: URL?
        /// "Made with SnagPlay" under the card. A reel's opening title leaves it to the end card.
        var showsMadeWith = true
    }

    /// How long the card stays on screen.
    static let duration: Double = 1.5
    /// The card's text and logo fade in over this; the background cuts in at once.
    static let fadeIn: Double = 0.3
}

/// The end card as a timeline step: `appendCard` makes room for it after the content, and
/// `EndCardStep` draws it there.
enum EndCardTimeline {
    /// `asset` with `EndCard.duration` more video at the end, and its own audio left as it is (the
    /// card is silent). The added stretch reuses the start of the video, only so every frame has a
    /// picture to replace: `EndCardStep` covers it completely.
    static func extended(_ asset: AVAsset, cardSource: AVAsset? = nil) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        let duration = try await asset.load(.duration)
        let range = CMTimeRange(start: .zero, duration: duration)
        guard let video = try await asset.loadTracks(withMediaType: .video).first,
              let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw SlowMoError.noVideoTrack }
        try track.insertTimeRange(range, of: video, at: .zero)
        track.preferredTransform = try await video.load(.preferredTransform)
        for audio in try await asset.loadTracks(withMediaType: .audio) {
            let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            try audioTrack?.insertTimeRange(range, of: audio, at: .zero)
        }
        // Use unscaled source footage for filler when content includes a freeze. Copying a
        // partial scaled composition segment can shorten the card on Mac Catalyst.
        let filler = try await cardSource?.loadTracks(withMediaType: .video).first ?? video
        try await appendCard(to: track, filler: filler, contentEnd: duration)
        return composition
    }

    /// Adds `EndCard.duration` of video to `track` after `contentEnd`, cut from the start of
    /// `filler` (stretched when that's shorter). A reel calls this once, after its last clip.
    static func appendCard(to track: AVMutableCompositionTrack, filler: AVAssetTrack, contentEnd: CMTime) async throws {
        let card = CMTime(seconds: EndCard.duration, preferredTimescale: 600)
        let range = try await filler.load(.timeRange)
        let available = range.duration
        let piece = CMTimeMinimum(available.isValid && available > .zero ? available : card, card)
        try track.insertTimeRange(CMTimeRange(start: range.start, duration: piece), of: filler, at: contentEnd)
        if piece < card {
            track.scaleTimeRange(CMTimeRange(start: contentEnd, duration: piece), toDuration: card)
        }
    }
}

/// Draws the end card over everything from `start` on (or until `end`: a reel's opening title):
/// the background at once, the logo and text fading in over `EndCard.fadeIn`.
struct EndCardStep: @unchecked Sendable {
    let background: CIImage
    let content: CIImage?
    /// Seconds into the exported file where the card begins (the content's own length).
    let start: Double
    /// Where it stops; nil runs to the end of the file.
    let end: Double?

    init?(card: EndCard, canvas: CGSize, start: Double, end: Double? = nil) {
        guard let drawn = EndCardRenderer.images(for: card, canvas: canvas) else { return nil }
        background = drawn.background
        content = drawn.content
        self.start = start
        self.end = end
    }

    func covers(_ time: Double) -> Bool { time >= start - 0.0005 && end.map { time < $0 - 0.0005 } ?? true }

    func apply(canvas: CGRect, time: Double) -> CIImage {
        guard let content else { return background }
        let opacity = min(1, max(0, (time - start) / EndCard.fadeIn))
        return Self.faded(content, opacity).composited(over: background).cropped(to: canvas)
    }

    /// `image` at `opacity` (premultiplied: every channel scaled).
    private static func faded(_ image: CIImage, _ opacity: Double) -> CIImage {
        guard opacity < 1 else { return image }
        let a = CGFloat(max(0, opacity))
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: a),
        ])
    }
}

/// Lays out and draws an end card with Core Text. Pure layout from the canvas: sizes scale with its
/// short side, and in 9:16 the content stays above the bottom 22 % where Instagram and TikTok put
/// their captions (decision 0019's safe area).
enum EndCardRenderer {
    struct Layout: Equatable {
        let unit: CGFloat
        /// Widest any line or the logo may be.
        let maxWidth: CGFloat
        let logoMax: CGSize
        let nameSize: CGFloat
        let nameMinSize: CGFloat
        let taglineSize: CGFloat
        let websiteSize: CGFloat
        let madeWithSize: CGFloat
        let gap: CGFloat
        /// Middle of the content block, from the bottom.
        let centerY: CGFloat
        /// Baseline area of "Made with", from the bottom.
        let madeWithY: CGFloat

        init(canvas: CGSize) {
            let unit = min(canvas.width, canvas.height)
            self.unit = unit
            let isTall = canvas.height > canvas.width
            maxWidth = canvas.width * (isTall ? 0.84 : 0.7)
            logoMax = CGSize(width: unit * (isTall ? 0.5 : 0.42), height: unit * (isTall ? 0.3 : 0.26))
            nameSize = unit * 0.075
            nameMinSize = unit * 0.045
            taglineSize = unit * 0.042
            websiteSize = unit * 0.036
            madeWithSize = unit * 0.03
            gap = unit * 0.03
            centerY = canvas.height * (isTall ? 0.56 : 0.54)
            madeWithY = isTall ? canvas.height * 0.24 : canvas.height * 0.07
        }
    }

    struct Drawn {
        let background: CIImage
        let content: CIImage?
    }

    static func images(for card: EndCard, canvas: CGSize) -> Drawn? {
        guard canvas.width >= 2, canvas.height >= 2 else { return nil }
        let rect = CGRect(origin: .zero, size: canvas)
        let color: BrandColor
        switch card {
        case .snagPlay: color = BrandingCopy.snagPlayBackground
        case .organizer(let organizer): color = organizer.accent
        }
        let background = CIImage(color: CIColor(color: color.uiColor)).cropped(to: rect)
        let content = drawContent(card, color: color, canvas: canvas).map { CIImage(cgImage: $0) }
        return Drawn(background: background, content: content)
    }

    private static func drawContent(_ card: EndCard, color: BrandColor, canvas: CGSize) -> CGImage? {
        let layout = Layout(canvas: canvas)
        guard let context = CGContext(
            data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let ink = color.isLight ? UIColor(white: 0.08, alpha: 1) : UIColor.white

        // The block, top to bottom: logo, name, tagline, website.
        var items: [Item] = []
        switch card {
        case .snagPlay:
            items.append(.text(fitted(AppInfo.name, size: layout.nameSize * 1.2, minSize: layout.nameMinSize, weight: .heavy,
                                      color: BrandColor.snagPlay.uiColor, maxWidth: layout.maxWidth)))
            items.append(.text(fitted(BrandingCopy.snagPlayTagline, size: layout.taglineSize, minSize: layout.taglineSize * 0.7,
                                      weight: .regular, color: UIColor(white: 1, alpha: 0.85), maxWidth: layout.maxWidth)))
        case .organizer(let organizer):
            if let logo = organizer.logo.flatMap({ loadLogo($0, maxPixels: max(layout.logoMax.width, layout.logoMax.height) * 2) }) {
                items.append(.logo(logo, fit(CGSize(width: logo.width, height: logo.height), in: layout.logoMax)))
            }
            items.append(.text(fitted(organizer.name, size: layout.nameSize, minSize: layout.nameMinSize, weight: .bold,
                                      color: ink, maxWidth: layout.maxWidth)))
            if let tagline = organizer.tagline?.nonEmpty {
                items.append(.text(fitted(tagline, size: layout.taglineSize, minSize: layout.taglineSize * 0.75, weight: .regular,
                                          color: ink.withAlphaComponent(0.9), maxWidth: layout.maxWidth)))
            }
            if let website = organizer.website?.nonEmpty {
                items.append(.text(fitted(website, size: layout.websiteSize, minSize: layout.websiteSize * 0.75, weight: .medium,
                                          color: ink.withAlphaComponent(0.8), maxWidth: layout.maxWidth)))
            }
        }
        let total = items.map(\.height).reduce(0, +) + layout.gap * CGFloat(max(items.count - 1, 0))
        var top = layout.centerY + total / 2
        for item in items {
            switch item {
            case .logo(let image, let size):
                context.interpolationQuality = .high
                context.draw(image, in: CGRect(x: (canvas.width - size.width) / 2, y: top - size.height, width: size.width, height: size.height))
            case .text(let line):
                draw(line, centeredAt: canvas.width / 2, top: top, in: context)
            }
            top -= item.height + layout.gap
        }

        if case .organizer(let organizer) = card, organizer.showsMadeWith {
            let madeWith = fitted(BrandingCopy.madeWith, size: layout.madeWithSize, minSize: layout.madeWithSize, weight: .medium,
                                  color: ink.withAlphaComponent(0.75), maxWidth: layout.maxWidth)
            draw(madeWith, centeredAt: canvas.width / 2, top: layout.madeWithY + madeWith.height, in: context)
        }
        return context.makeImage()
    }

    // MARK: Pieces

    private enum Item {
        case logo(CGImage, CGSize)
        case text(Line)

        var height: CGFloat {
            switch self {
            case .logo(_, let size): size.height
            case .text(let line): line.height
            }
        }
    }

    struct Line {
        let line: CTLine
        let width: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
        var height: CGFloat { ascent + descent }
    }

    /// One line at `size`, shrunk down to `minSize` to fit `maxWidth`, then cut with "…".
    static func fitted(_ string: String, size: CGFloat, minSize: CGFloat, weight: UIFont.Weight, color: UIColor, maxWidth: CGFloat) -> Line {
        func make(_ fontSize: CGFloat) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
                .font: UIFont.systemFont(ofSize: fontSize, weight: weight), .foregroundColor: color,
            ]))
        }
        var fontSize = size
        var line = make(fontSize)
        while CTLineGetTypographicBounds(line, nil, nil, nil) > maxWidth, fontSize > minSize {
            fontSize = max(minSize, fontSize * 0.92)
            line = make(fontSize)
        }
        if CTLineGetTypographicBounds(line, nil, nil, nil) > maxWidth {
            let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: [
                .font: UIFont.systemFont(ofSize: fontSize, weight: weight), .foregroundColor: color,
            ]))
            // Core Text can come out a fraction wider than asked: ask for less until it fits.
            let full = line
            var limit = maxWidth
            repeat {
                line = CTLineCreateTruncatedLine(full, Double(limit), .end, ellipsis) ?? full
                limit -= 2
            } while CTLineGetTypographicBounds(line, nil, nil, nil) > maxWidth && limit > maxWidth * 0.8
        }
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        return Line(line: line, width: width, ascent: ascent, descent: descent)
    }

    private static func draw(_ line: Line, centeredAt x: CGFloat, top: CGFloat, in context: CGContext) {
        context.textPosition = CGPoint(x: x - line.width / 2, y: top - line.ascent)
        CTLineDraw(line.line, context)
    }

    /// `size` scaled to fit inside `box`, keeping its shape (never up past the box).
    static func fit(_ size: CGSize, in box: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = min(box.width / size.width, box.height / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private static func loadLogo(_ url: URL, maxPixels: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(maxPixels)),
        ] as CFDictionary)
    }
}
