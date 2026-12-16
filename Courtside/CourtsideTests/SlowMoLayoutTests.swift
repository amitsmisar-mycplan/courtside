import CoreGraphics
import XCTest
@testable import Courtside

/// The Slow Mo sheet's size: bigger on the Mac and held inside its window, unchanged on the phone.
final class SlowMoLayoutTests: XCTestCase {
    func testThePhoneSizesTheSheetItself() {
        XCTAssertNil(SlowMoLayout.minimumSheetSize(fitting: CGSize(width: 1200, height: 1200), isMac: false))
        XCTAssertNil(SlowMoLayout.minimumSheetSize(fitting: .zero, isMac: false))
    }

    func testTheMacOpensAtItsPreferredSizeInABigWindow() {
        XCTAssertEqual(SlowMoLayout.minimumSheetSize(fitting: CGSize(width: 1800, height: 1150), isMac: true),
                       SlowMoLayout.macPreferredSize)
        XCTAssertEqual(SlowMoLayout.minimumSheetSize(fitting: .zero, isMac: true), SlowMoLayout.macPreferredSize,
                       "No window known: the preferred size")
    }

    func testTheMacSheetNeverOutgrowsAShortWindow() throws {
        let size = try XCTUnwrap(SlowMoLayout.minimumSheetSize(fitting: CGSize(width: 1300, height: 780), isMac: true))
        XCTAssertEqual(size.width, SlowMoLayout.macPreferredSize.width)
        XCTAssertEqual(size.height, 780 - SlowMoLayout.windowMargin)
        let narrow = try XCTUnwrap(SlowMoLayout.minimumSheetSize(fitting: CGSize(width: 700, height: 1150), isMac: true))
        XCTAssertEqual(narrow.width, 700 - SlowMoLayout.windowMargin)
    }

    func testThePosterCap() {
        XCTAssertEqual(SlowMoLayout.posterMaxHeight, Platform.isMac ? 420 : 340, "The phone keeps 340")
        // A 16:9 poster at the Mac's preferred width (less the editor's padding) reaches the cap, so a
        // portrait clip's poster is no taller than a landscape one's.
        XCTAssertGreaterThanOrEqual((SlowMoLayout.macPreferredSize.width - 32) * 9 / 16, 420)
    }
}
