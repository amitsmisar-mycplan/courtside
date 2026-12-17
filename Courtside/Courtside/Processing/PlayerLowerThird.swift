import CoreImage
import CoreText
import UIKit

/// A value snapshot of an existing tag, never a live model on the export thread.
struct PlayerLowerThird: Hashable, Sendable {
    let name: String
    let number: String?
    let colorName: String

    @MainActor static func forExport(player: Player?, enabled: Bool = PlayerLowerThirdSettings.isEnabled()) -> Self? {
        guard enabled, let player,
              let cleaned = Player.cleaned(name: player.name, number: player.number ?? "") else { return nil }
        return Self(name: cleaned.name, number: cleaned.number, colorName: player.color.rawValue)
    }

    var title: String { number.map { "#\($0)  \(name)" } ?? name }
}

enum PlayerLowerThirdSettings {
    static let key = "playerLowerThirdOnExports"
    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }
}

/// Output seconds, including rendered slow motion. Reels restart this clock for each segment.
enum PlayerLowerThirdTiming {
    static func windows(duration: Double) -> [OverlayWindow] {
        guard duration.isFinite, duration > 0 else { return [] }
        return [OverlayWindow(start: 0, end: min(3, duration))]
    }

    static func fade(duration: Double) -> Double { min(0.3, max(0, duration) / 4) }
}

/// Reserve room for both game labels and branding even when either is switched off.
struct PlayerLowerThirdPlacement {
    let frame: CGRect
    let fontSize: CGFloat
    let padding: CGFloat
    let accentWidth: CGFloat

    init(canvas: CGSize) {
        let unit = min(canvas.width, canvas.height)
        let label = LabelPlacement(canvas: canvas)
        let mark = WatermarkPlacement(canvas: canvas)
        let brandingHeight = mark.isTall ? mark.fontSize * 1.5 + mark.inset * 2 : 0
        padding = unit * 0.018
        fontSize = unit * 0.036
        accentWidth = unit * 0.006
        frame = CGRect(x: ceil(label.origin.x), y: ceil(label.origin.y + WatermarkPlacement.labelBoxMaxHeight(label)
                       + brandingHeight + unit * 0.016),
                       width: floor(label.maxBoxWidth), height: ceil(fontSize * 1.5 + padding * 2))
    }
}

struct PlayerLowerThirdStep: ExportFrameStep {
    let player: PlayerLowerThird

    func prepared(canvas: CGSize, duration: Double) -> ExportFrameStep {
        guard let image = Self.image(player: player, canvas: canvas) else { return self }
        return TimedOverlay(image: image, windows: PlayerLowerThirdTiming.windows(duration: duration),
                            fade: PlayerLowerThirdTiming.fade(duration: duration))
    }

    func apply(to image: CIImage, canvas: CGRect, time: Double) -> CIImage { image }

    static func image(player: PlayerLowerThird, canvas: CGSize) -> CIImage? {
        guard canvas.width > 0, canvas.height > 0 else { return nil }
        let layout = PlayerLowerThirdPlacement(canvas: canvas)
        let size = layout.frame.size
        guard let context = CGContext(data: nil, width: Int(ceil(size.width)), height: Int(ceil(size.height)),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(UIColor(white: 0.06, alpha: 0.85).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        let colors: [String: UIColor] = ["blue": .systemBlue, "red": .systemRed, "green": .systemGreen,
                                        "orange": .systemOrange, "purple": .systemPurple, "teal": .systemTeal,
                                        "pink": .systemPink, "yellow": .systemYellow]
        context.setFillColor((colors[player.colorName] ?? .systemBlue).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: layout.accentWidth, height: size.height))
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: layout.fontSize, weight: .semibold),
            .foregroundColor: UIColor.white,
        ]
        // Keep jersey numbers at the front; ellipsize long names on a single line.
        let text = player.title.components(separatedBy: .newlines).joined(separator: " ")
        let original = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
        let width = size.width - layout.padding * 2 - layout.accentWidth
        let line = CTLineCreateTruncatedLine(original, Double(width), .end, token) ?? original
        var ascent: CGFloat = 0, descent: CGFloat = 0
        CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        context.saveGState()
        context.clip(to: CGRect(x: layout.padding + layout.accentWidth, y: 0, width: width, height: size.height))
        context.textPosition = CGPoint(x: layout.padding + layout.accentWidth,
                                       y: (size.height - ascent - descent) / 2 + descent)
        CTLineDraw(line, context)
        context.restoreGState()
        guard let image = context.makeImage() else { return nil }
        return CIImage(cgImage: image).transformed(by: CGAffineTransform(translationX: layout.frame.minX,
                                                                       y: layout.frame.minY))
    }
}
