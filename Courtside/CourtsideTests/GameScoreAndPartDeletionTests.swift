import SwiftData
import XCTest
@testable import Courtside

@MainActor
final class GameScoreAndPartDeletionTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var files: [URL] = []

    override func setUp() async throws {
        container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        StorageManager.prepareDirectories()
    }

    override func tearDown() async throws {
        files.forEach(StorageManager.removeFile(at:))
        container = nil
    }

    private func file(_ url: URL) throws {
        files.append(url)
        try Data("test fixture".utf8).write(to: url)
    }

    private func game() throws -> Game {
        let name = StorageManager.makeGameVideoFilename(id: UUID(), fileExtension: "mov")
        let game = Game(label: "Test", recordedAt: .now, videoFilename: name,
                        durationSeconds: 30, source: .imported, videoFileSize: 12)
        context.insert(game)
        try file(StorageManager.videoURL(for: game.firstPart))
        try context.save()
        return game
    }

    private func addPart(to game: Game) throws -> GamePart {
        let part = GamePart(index: game.nextPartIndex, videoFilename: "\(UUID()).mov",
                            durationSeconds: 20, videoFileSize: 12, recordedAt: .now)
        context.insert(part)
        part.game = game
        try file(StorageManager.videoURL(for: part))
        try context.save()
        return part
    }

    func testResultRequiresBothScoresAndUsesOurPerspective() throws {
        let game = try game()
        XCTAssertNil(game.result)
        game.ourScore = 0
        XCTAssertNil(game.result)
        game.theirScore = 0
        XCTAssertEqual(game.result, .tie)
        game.ourScore = 54
        game.theirScore = 48
        XCTAssertEqual(game.result, .win)
        game.ourScore = 47
        XCTAssertEqual(game.result, .loss)
        game.ourScore = nil
        XCTAssertNil(game.result)
        game.ourScore = -1
        XCTAssertNil(game.result)
    }

    func testScoreDraftRejectsPartialNegativeOverflowAndNonNumericInput() throws {
        var draft = GameScoreDraft(game: try game())
        draft.theirs = "12"
        for invalid in ["", "-1", "1000", "1.5", "abc", " 1", "１２"] {
            draft.ours = invalid
            XCTAssertFalse(draft.isValid, invalid)
        }
        for valid in ["0", "54", "999"] {
            draft.ours = valid
            XCTAssertTrue(draft.isValid, valid)
        }
    }

    func testSkippingDraftLeavesExistingScoresAndOtherDetailsUntouched() throws {
        let game = try game()
        game.ourScore = 54
        game.theirScore = 48
        game.notes = "Keep me"
        var draft = GameScoreDraft(game: game)
        XCTAssertEqual(draft.ours, "54")
        XCTAssertEqual(draft.theirs, "48")
        draft.ours = "1"
        draft.theirs = "2"
        // Skip discards the draft without calling save.
        XCTAssertEqual(game.ourScore, 54)
        XCTAssertEqual(game.theirScore, 48)
        XCTAssertEqual(game.notes, "Keep me")
    }

    func testSavingScoreUpdatesTheGameAcrossPartsAndInvalidSaveDoesNothing() throws {
        let game = try game()
        _ = try addPart(to: game)
        game.notes = "Keep me"
        var draft = GameScoreDraft(game: game)
        draft.ours = "54"
        draft.theirs = "48"
        try draft.save(to: game, in: context)
        XCTAssertEqual(game.scoreText, "54–48")
        XCTAssertEqual(game.result, .win)
        XCTAssertEqual(game.parts.count, 2)
        XCTAssertEqual(game.notes, "Keep me")
        draft.ours = ""
        try draft.save(to: game, in: context)
        XCTAssertEqual(game.scoreText, "54–48")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Game>()).first?.ourScore, 54)
    }

    func testDeletePartPreservesMarksClipAssetsOtherFootageAndKeep() throws {
        let game = try game()
        let part = try addPart(to: game)
        let other = try self.game()
        game.keepsVideo = true
        part.processedAt = .now
        let processedAt = part.processedAt
        let mark = Mark(offsetSeconds: 10)
        context.insert(mark)
        mark.game = game
        mark.part = part
        let pending = Mark(offsetSeconds: 18)
        context.insert(pending)
        pending.game = game
        pending.part = part
        let clip = Clip(id: mark.id, filename: "\(UUID()).mov", startSeconds: 0, endSeconds: 15, fileSize: 12)
        context.insert(clip)
        clip.game = game
        clip.part = part
        mark.isExtracted = true
        clip.slowMoFilename = "\(UUID()).mov"
        let assets = [clip.fileURL, StorageManager.clipURL(filename: clip.slowMoFilename!),
                      StorageManager.thumbnailURL(forClipID: clip.id)]
        try assets.forEach(file)
        let suggestion = SuggestedMoment(seconds: 17, score: 2, sound: .cheering)
        context.insert(suggestion)
        suggestion.part = part
        let scan = StorageManager.momentScanURL(forPartID: part.id)
        try file(scan)
        try context.save()

        try StorageManager.deletePartVideo(part, in: context)

        XCTAssertFalse(part.isVideoAvailable)
        XCTAssertFalse(StorageManager.fileExists(at: StorageManager.videoURL(for: part)))
        XCTAssertTrue(assets.allSatisfy(StorageManager.fileExists(at:)))
        XCTAssertTrue(StorageManager.fileExists(at: StorageManager.videoURL(for: game.firstPart)))
        XCTAssertTrue(StorageManager.fileExists(at: StorageManager.videoURL(for: other.firstPart)))
        XCTAssertEqual(game.parts.count, 2)
        XCTAssertEqual(game.nextPartIndex, 2)
        XCTAssertEqual(game.marks.count, 2)
        XCTAssertEqual(game.clips.count, 1)
        XCTAssertTrue(clip.part === part)
        XCTAssertTrue(pending.part === part)
        XCTAssertTrue(game.extractableMarks.isEmpty)
        XCTAssertTrue(game.keepsVideo)
        XCTAssertEqual(part.processedAt, processedAt)
        XCTAssertFalse(StorageManager.fileExists(at: scan))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SuggestedMoment>()), 0)
    }

    func testDeleteFirstAndLastSourceKeepsPartIdentityAndNewPartNumbering() throws {
        let game = try game()
        let first = game.firstPart
        let second = try addPart(to: game)
        try StorageManager.deletePartVideo(first, in: context)
        XCTAssertTrue(game.firstPart === first)
        XCTAssertTrue(second.isVideoAvailable)
        try StorageManager.deletePartVideo(second, in: context)
        XCTAssertFalse(game.isVideoAvailable)
        XCTAssertEqual(game.parts.count, 2)
        XCTAssertEqual(try addPart(to: game).index, 2)
        XCTAssertTrue(game.isVideoAvailable)
    }

    func testMissingAndRepeatedDeletionAreSafe() throws {
        let game = try game()
        let part = game.firstPart
        // Remove only this test fixture to simulate an already-missing source.
        StorageManager.removeFile(at: StorageManager.videoURL(for: part))
        try StorageManager.deletePartVideo(part, in: context)
        try StorageManager.deletePartVideo(part, in: context)
        XCTAssertFalse(part.isVideoAvailable)
        XCTAssertEqual(game.parts.count, 1)
    }

    func testRemovalFailureKeepsAvailabilityAndSuggestions() throws {
        let game = try game()
        let part = game.firstPart
        let suggestion = SuggestedMoment(seconds: 10, score: 2, sound: .cheering)
        context.insert(suggestion)
        suggestion.part = part
        try context.save()
        XCTAssertThrowsError(try StorageManager.deletePartVideo(part, in: context, remove: { _ in
            throw CocoaError(.fileWriteNoPermission)
        }))
        XCTAssertTrue(part.isVideoAvailable)
        XCTAssertTrue(StorageManager.fileExists(at: StorageManager.videoURL(for: part)))
        XCTAssertEqual(part.suggestions.count, 1)
    }

    func testMacDeletionWaitsForScansEvenOnAnotherPart() async throws {
        let game = try game()
        let second = try addPart(to: game)
        let session = MacGameSession(game: game, context: context)
        defer { session.tearDown() }
        let finder = MomentFinder()
        XCTAssertTrue(finder.start(part: second, context: context))
        XCTAssertThrowsError(try session.deleteVideo(of: game.firstPart))
        XCTAssertTrue(game.firstPart.isVideoAvailable)
        XCTAssertTrue(StorageManager.fileExists(at: StorageManager.videoURL(for: game.firstPart)))
        finder.cancel()
        await finder.waitUntilDone()
        try session.deleteVideo(of: game.firstPart)
        XCTAssertFalse(game.firstPart.isVideoAvailable)
    }

    func testMacDeletionReleasesSelectedPlayerAndSelectsRemainingPart() throws {
        let game = try game()
        let second = try addPart(to: game)
        let session = MacGameSession(game: game, context: context)
        defer { session.tearDown() }
        XCTAssertTrue(session.part === game.firstPart)
        try session.deleteVideo(of: game.firstPart)
        XCTAssertTrue(session.part === second)
        try session.deleteVideo(of: second)
        XCTAssertNil(session.marking)
        XCTAssertNil(session.moments)
        XCTAssertFalse(session.mark())
    }
}
