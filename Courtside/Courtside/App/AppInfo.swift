import Foundation

/// The app's name as people see it (decision 0036). Every user-visible mention of the app uses this; the
/// home-screen name and the permission prompts carry the same name in the project's build settings, and
/// `AppInfoTests` checks they agree. The code, project and storage keep the working name "Courtside".
enum AppInfo {
    static let name = "SnagPlay"
}
