import XCTest
@testable import Courtside

/// The app's visible name (decision 0036) is set in two places, `AppInfo.name` and the build settings
/// behind the home-screen name and permission prompts. A rename that changes only one fails here.
final class AppInfoTests: XCTestCase {
    func testHomeScreenNameAndPermissionPromptsUseTheAppsName() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["CFBundleDisplayName"] as? String, AppInfo.name)
        for key in ["NSCameraUsageDescription", "NSMicrophoneUsageDescription", "NSPhotoLibraryAddUsageDescription"] {
            let text = try XCTUnwrap(info[key] as? String, key)
            XCTAssertTrue(text.hasPrefix(AppInfo.name + " "), "\(key): \(text)")
            XCTAssertFalse(text.contains("Courtside"), "\(key): \(text)")
        }
    }
}
