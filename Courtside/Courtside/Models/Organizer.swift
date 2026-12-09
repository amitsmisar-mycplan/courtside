import Foundation
import SwiftData
import UIKit

/// A tournament organizer's branding, for the end card on exported videos (decision 0037). Only a
/// branding profile: no teams, rosters, games or accounts hang off it. Its logo is a copy in app
/// storage, named by `logoFilename` (relative; `StorageManager` builds the URL) and removed with it.
@Model final class Organizer {
    var id: UUID
    var name: String
    /// One line under the name, if any.
    var tagline: String?
    /// Shown as text on the card ("hoopsleague.com"); never opened as a link.
    var website: String?
    /// The card's background, "RRGGBB".
    var accentHex: String
    var logoFilename: String?
    var createdAt: Date

    init(id: UUID = UUID(), name: String, tagline: String? = nil, website: String? = nil,
         accent: BrandColor = .snagPlay, logoFilename: String? = nil, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.tagline = tagline
        self.website = website
        self.accentHex = accent.hex
        self.logoFilename = logoFilename
        self.createdAt = createdAt
    }
}

extension Organizer {
    var accent: BrandColor {
        get { BrandColor(hex: accentHex) ?? .snagPlay }
        set { accentHex = newValue.hex }
    }

    var logoURL: URL? { logoFilename.map(StorageManager.organizerLogoURL(filename:)) }

    /// What the end card draws for this organizer.
    var card: EndCard {
        .organizer(EndCard.OrganizerCard(name: name, tagline: tagline, website: website, accent: accent, logo: logoURL))
    }

    /// All organizers, by name.
    @MainActor static func all(in context: ModelContext) -> [Organizer] {
        let organizers = (try? context.fetch(FetchDescriptor<Organizer>())) ?? []
        return organizers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// An sRGB color stored as "RRGGBB", so it survives without a migration and reads the same on every phone.
struct BrandColor: Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    /// The app's orange (the asset catalog's accent color).
    static let snagPlay = BrandColor(red: 0.94, green: 0.42, blue: 0.13)

    /// Kept to 8 bits a channel, as stored, so a color equals itself after a round trip through hex.
    init(red: Double, green: Double, blue: Double) {
        func channel(_ value: Double) -> Double { (min(max(value, 0), 1) * 255).rounded() / 255 }
        self.red = channel(red)
        self.green = channel(green)
        self.blue = channel(blue)
    }

    init?(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    /// From a color picked on screen, converted to sRGB (wide-gamut picks are clamped).
    init(_ color: UIColor) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        if !color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            var white: CGFloat = 0
            color.getWhite(&white, alpha: &alpha)
            (red, green, blue) = (white, white, white)
        }
        self.init(red: Double(red), green: Double(green), blue: Double(blue))
    }

    var hex: String {
        String(format: "%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: 1) }

    /// True when dark text reads better on it than white (relative luminance, WCAG).
    var isLight: Bool {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        // Contrast with white vs. with near-black (0.02): pick the higher.
        return (luminance + 0.05) / 0.07 > 1.05 / (luminance + 0.05)
    }
}
