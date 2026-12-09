import UIKit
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

#if targetEnvironment(macCatalyst)
/// The real window of the app the suite runs in.
@MainActor
final class MacWindowTests: XCTestCase {
    func testTheWindowResizesButNotBelowTheMinimum() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        MacWindow.configure()
        let origin = scene.effectiveGeometry.systemFrame.origin

        scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(origin: origin, size: CGSize(width: 300, height: 300)))) { _ in }
        try await Task.sleep(nanoseconds: 1_000_000_000)
        let small = scene.effectiveGeometry.systemFrame.size
        XCTAssertGreaterThanOrEqual(small.width, MacWindow.minimumSize.width - 1, "\(small)")
        XCTAssertGreaterThanOrEqual(small.height, MacWindow.minimumSize.height - 1, "\(small)")

        let large = CGSize(width: 1200, height: 800)
        scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(origin: origin, size: large))) { _ in }
        try await Task.sleep(nanoseconds: 1_000_000_000)
        XCTAssertEqual(scene.effectiveGeometry.systemFrame.size.width, large.width, accuracy: 2)
    }
}
#endif
