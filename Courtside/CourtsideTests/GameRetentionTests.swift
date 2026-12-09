import XCTest
@testable import Courtside

final class GameRetentionTests: XCTestCase {
    private func makeGame() -> Game {
        Game(
            label: "Test",
            recordedAt: .now,
            videoFilename: "x.mov",
            durationSeconds: 600,
            source: .imported,
            videoFileSize: 1
        )
    }

    func testUnprocessedGameNeverExpires() {
        XCTAssertNil(makeGame().videoExpiresAt)
    }

    func testUnansweredPromptExpiresSevenDaysAfterProcessing() {
        let game = makeGame()
        let processedAt = Date(timeIntervalSince1970: 1_000_000)
        game.firstPart.processedAt = processedAt
        XCTAssertEqual(game.firstPart.videoExpiry(keepingEveryVideo: false), processedAt.addingTimeInterval(7 * 24 * 60 * 60))
    }

    func testKeptVideoNeverExpires() {
        let game = makeGame()
        game.firstPart.processedAt = .now
        game.keepsVideo = true
        XCTAssertNil(game.videoExpiresAt)
    }

    func testDeletedVideoHasNoExpiry() {
        let game = makeGame()
        game.firstPart.processedAt = .now
        game.firstPart.isVideoAvailable = false
        XCTAssertNil(game.videoExpiresAt)
    }

    // MARK: The Mac keeps every video (decision 0040)

    func testOnTheMacAProcessedVideoNeverExpires() {
        let game = makeGame()
        game.firstPart.processedAt = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(game.firstPart.videoExpiry(keepingEveryVideo: true))
    }

    func testEachPlatformUsesItsOwnRule() {
        let game = makeGame()
        game.firstPart.processedAt = .now
        #if targetEnvironment(macCatalyst)
        XCTAssertTrue(Platform.keepsGameVideos)
        XCTAssertNil(game.videoExpiresAt, "nothing on the Mac shows or uses an expiry date")
        #else
        XCTAssertFalse(Platform.keepsGameVideos)
        XCTAssertNotNil(game.videoExpiresAt, "the iPhone's 7-day rule is unchanged")
        #endif
    }
}
