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

        // Asked for far less than the minimum, it stops at the minimum: 900×650 UIKit points, which macOS may
        // report scaled to the screen (×0.77, "Scaled to match iPad").
        let small = try await resize(scene, to: CGSize(width: 300, height: 300), from: origin)
        let scale = small.width / MacWindow.minimumSize.width
        XCTAssertTrue(abs(scale - 1) < 0.01 || abs(scale - 0.77) < 0.01, "stopped at \(small)")
        XCTAssertEqual(small.height / MacWindow.minimumSize.height, scale, accuracy: 0.01, "\(small)")

        // And it grows again when asked.
        let large = try await resize(scene, to: CGSize(width: 1300, height: 900), from: origin)
        XCTAssertGreaterThan(large.width, small.width * 1.3, "\(large)")
    }

    /// Asks for `size` and waits until the window has stopped changing.
    private func resize(_ scene: UIWindowScene, to size: CGSize, from origin: CGPoint) async throws -> CGSize {
        scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(origin: origin, size: size))) { _ in }
        var last = CGSize.zero
        for _ in 0..<30 {
            try await Task.sleep(nanoseconds: 200_000_000)
            let now = scene.effectiveGeometry.systemFrame.size
            if now == last { return now }
            last = now
        }
        return last
    }
}
#endif
