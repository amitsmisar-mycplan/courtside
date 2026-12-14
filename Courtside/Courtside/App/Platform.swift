import UIKit

/// The one place that knows whether SnagPlay runs on an iPhone or as the founder's Mac admin tool (decision 0040).
/// Mac differences read a capability here instead of checking the platform themselves.
enum Platform {
    #if targetEnvironment(macCatalyst)
    static let isMac = true
    #else
    static let isMac = false
    #endif

    /// Recording needs a phone on a tripod; the Mac has no Record buttons and no lens choice.
    static var canRecord: Bool { !isMac }

    /// Orientation locks, auto-lock, brightness and haptics belong to a phone; on the Mac they're skipped.
    static var controlsDevice: Bool { !isMac }

    /// The Mac gets one split-view window (games beside the selected game, marking in place); the phone keeps its
    /// pushed screens. Chosen by platform, never by size class, so no iPad layout can come from it.
    static var usesSplitWindow: Bool { isMac }

    /// The Mac exports finished clips, reels and recaps into a folder the founder picks, for handing to
    /// organizers; the phone saves to Photos and shares (decision 0041).
    static var exportsToFolder: Bool { isMac }

    /// On the Mac, game videos are kept until the founder deletes them: nothing expires after 7 days.
    static var keepsGameVideos: Bool { isMac }

    /// The Mac keeps its library in the App Sandbox container. Outside it, "Documents" would be the
    /// founder's own ~/Documents, so the Mac build refuses to start rather than write game files there.
    static var hasPrivateStorage: Bool {
        !isMac || ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }
}

/// The heavy tap felt on every mark. Silent on the Mac, which has no haptics.
@MainActor
final class MarkHaptics {
    private let generator = Platform.controlsDevice ? UIImpactFeedbackGenerator(style: .heavy) : nil

    func prepare() { generator?.prepare() }
    func impactOccurred() { generator?.impactOccurred() }
}
