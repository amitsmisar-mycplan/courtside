import XCTest
@testable import Courtside

/// The Mac differences of decision 0040, on whichever destination the suite runs.
@MainActor
final class PlatformTests: XCTestCase {
    func testCapabilitiesMatchTheDestination() {
        #if targetEnvironment(macCatalyst)
        XCTAssertTrue(Platform.isMac)
        XCTAssertFalse(Platform.canRecord, "no Record buttons or lens choice on the Mac")
        XCTAssertFalse(Platform.controlsDevice, "no orientation locks, auto-lock, brightness or haptics")
        #else
        XCTAssertFalse(Platform.isMac)
        XCTAssertTrue(Platform.canRecord)
        XCTAssertTrue(Platform.controlsDevice)
        #endif
    }

    /// The suite runs inside the app, so this is the app's own storage: never the founder's ~/Documents.
    func testStorageIsPrivate() {
        XCTAssertTrue(Platform.hasPrivateStorage)
        #if targetEnvironment(macCatalyst)
        XCTAssertTrue(StorageManager.gamesDirectory.path.contains("/Library/Containers/"), StorageManager.gamesDirectory.path)
        #endif
    }

    func testOrientationLocksAreSkippedOnTheMac() {
        let before = AppDelegate.orientationMask
        OrientationLock.set(.landscape)
        #if targetEnvironment(macCatalyst)
        XCTAssertEqual(AppDelegate.orientationMask, before)
        #else
        XCTAssertEqual(AppDelegate.orientationMask, .landscape)
        #endif
        OrientationLock.set(.portrait)
        AppDelegate.orientationMask = before
    }
}
