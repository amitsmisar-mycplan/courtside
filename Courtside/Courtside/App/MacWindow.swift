import OSLog
import SwiftUI
import UIKit

/// The Mac window (decision 0040): freely resizable above a minimum, and opened at a comfortable size on every
/// launch (macOS doesn't keep a Catalyst window's size between launches). Does nothing on iPhone.
/// Sizes are UIKit points, which "Scaled to match iPad" shows at 77%: 1500×1000 is about 1150×770 on screen.
@MainActor
enum MacWindow {
    static let minimumSize = CGSize(width: 900, height: 600)
    static let openingSize = CGSize(width: 1500, height: 1000)
    private static let log = Logger(subsystem: "Courtside", category: "MacWindow")
    /// Windows already sized: the Games list appears again after every Back, which mustn't resize it.
    private static var sized: Set<String> = []

    static func configure() {
        // The Mac window APIs don't exist in the iPhone SDK, so this compiles away there.
        #if targetEnvironment(macCatalyst)
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.sizeRestrictions?.minimumSize = minimumSize
            // The window's own title ("Games") was drawn faintly over the game beside the sidebar;
            // each column already shows its own title (decision 0041).
            scene.titlebar?.titleVisibility = .hidden
            guard sized.insert(scene.session.persistentIdentifier).inserted else { continue }
            // Never larger than 90% of the screen, so it fits a small MacBook.
            let screen = scene.screen.bounds.size
            let size = CGSize(width: min(openingSize.width, screen.width * 0.9), height: min(openingSize.height, screen.height * 0.9))
            // Asked for too early, while macOS is still placing the window, the size is ignored.
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                let origin = scene.effectiveGeometry.systemFrame.origin
                scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(origin: origin, size: size))) { error in
                    log.error("Couldn't size the Mac window: \(error.localizedDescription, privacy: .public)")
                }
            }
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
