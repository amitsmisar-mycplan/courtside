import SwiftUI
import UIKit

/// The Mac window (decision 0040): freely resizable above a minimum, and opened at a comfortable size
/// the first time. After that macOS remembers whatever size the founder leaves it at. Does nothing on iPhone.
@MainActor
enum MacWindow {
    static let minimumSize = CGSize(width: 800, height: 600)
    static let firstSize = CGSize(width: 1200, height: 820)
    private static let sizedKey = "macWindowFirstSized"

    static func configure(defaults: UserDefaults = .standard) {
        // The Mac window APIs don't exist in the iPhone SDK, so this compiles away there.
        #if targetEnvironment(macCatalyst)
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.sizeRestrictions?.minimumSize = minimumSize
            guard !defaults.bool(forKey: sizedKey) else { continue }
            let origin = scene.effectiveGeometry.systemFrame.origin
            scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(origin: origin, size: firstSize))) { _ in }
            defaults.set(true, forKey: sizedKey)
        }
        #endif
    }
}

extension View {
    /// Applies `MacWindow`'s sizing once the window exists.
    func macWindowSizing() -> some View {
        onAppear { MacWindow.configure() }
    }
}
