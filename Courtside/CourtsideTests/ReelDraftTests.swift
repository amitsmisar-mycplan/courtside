import AVFoundation
import SwiftData
import XCTest
@testable import Courtside

@MainActor final class ReelDraftTests: XCTestCase {
    private var directory: URL!
    private var clips: [URL] = []
    private var sessions: [ReelSession] = []

    override func setUp() async throws {
        StorageManager.prepareDirectories()
        directory = FileManager.default.temporaryDirectory.appending(path: "draft-test-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    override func tearDown() async throws {
        sessions.forEach { $0.close() }
        clips.forEach { try? FileManager.default.removeItem(at: $0) }
        try? FileManager.default.removeItem(at: directory)
    }
    private func item(_ start: Double = 0) throws -> ReelItem {
        let name = "draft-test-\(UUID()).mov"
        let file = StorageManager.clipURL(filename: name)
        try Data("owned test clip".utf8).write(to: file)
        clips.append(file)
        return ReelItem(clipID: UUID(), gameID: UUID(), gameTitle: "Eagles", gameDate: .distantPast,
                        startSeconds: start, clipFilename: name, duration: 4)
    }
    private func session(_ items: [ReelItem], kind: ReelSession.Kind = .game) -> ReelSession {
        let result = ReelSession(kind: kind, items: items)
        sessions.append(result)
        return result
    }
    private func saved(_ reel: ReelSession) throws -> ReelDraft {
        XCTAssertTrue(reel.saveDraft(in: directory), reel.draftError ?? "")
        return try XCTUnwrap(StorageManager.loadReelDrafts(in: directory).first)
    }

    func testResumeFromDatabaseCanExportTheSavedArrangement() async throws {
        let container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self,
                                           SuggestedMoment.self, Player.self, Organizer.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let filename = "draft-test-\(UUID()).mov"
        let source = StorageManager.clipURL(filename: filename)
        clips.append(source)
        try await TestMedia.makeVideo(at: source, seconds: 1, fps: 30, size: CGSize(width: 320, height: 180), gray: 120, withTone: true)
        let clip = Clip(filename: filename, startSeconds: 0, endSeconds: 1, fileSize: 1)
        container.mainContext.insert(clip)
        try container.mainContext.save()
        let reel = ReelSession(kind: .recap, clips: [clip], context: container.mainContext)
        sessions.append(reel)
        reel.showsTitle = false
        reel.chooseEndCard(.none)
        reel.format = .wide
        let draft = try saved(reel)
        reel.close()
        let resumed = try ReelSession.resume(draft: draft, context: container.mainContext)
        sessions.append(resumed)
        XCTAssertEqual(resumed.items.map(\.clipID), [clip.id])
        let plan = try await resumed.plan(for: resumed.items)
        let output = directory.appending(path: "render.mov")
        try await ClipExtractor.exportReel(plan, to: output) { _ in }
        let length = try await AVURLAsset(url: output).load(.duration).seconds
        XCTAssertEqual(length, 1, accuracy: 0.1)
        XCTAssertTrue(StorageManager.fileExists(at: source))
    }

    func testRoundTripRestoresOrderAndAllEditingChoices() throws {
        let a = try item(0), b = try item(10)
        let reel = session([a, b], kind: .recap)
        reel.move(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        reel.title = "Weekend winners"
        reel.showsTitle = false
        reel.showsLabels = false
        reel.format = .tall
        reel.zoom = .tight
        reel.chooseEndCard(.snagPlay)
        reel.setSound(.none)
        let draft = try saved(reel)
        reel.close()
        let reopened = session([], kind: .recap)
        reopened.restoreDraft(draft, available: [a, b], in: directory)
        XCTAssertEqual(reopened.items.map(\.clipID), reel.items.map(\.clipID))
        XCTAssertEqual(reopened.title, "Weekend winners")
        XCTAssertFalse(reopened.showsTitle)
        XCTAssertFalse(reopened.showsLabels)
        XCTAssertEqual(reopened.format, .tall)
        XCTAssertEqual(reopened.zoom, .tight)
        XCTAssertEqual(reopened.endCardChoice, .snagPlay)
        XCTAssertEqual(reopened.sound, .none)
        XCTAssertFalse(reopened.hasUnsavedDraftChanges)
        XCTAssertEqual(reopened.draftID, draft.id)
    }

    func testSavingAgainUpdatesOneDraftAndDiscardLeavesSavedRevision() throws {
        let reel = session([try item()])
        let first = try saved(reel)
        reel.title = "Second revision"
        XCTAssertTrue(reel.hasUnsavedDraftChanges)
        let second = try saved(reel)
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(try StorageManager.loadReelDrafts(in: directory).count, 1)
        reel.title = "Unsaved change"
        reel.close()
        XCTAssertEqual(try StorageManager.loadReelDrafts(in: directory).first?.state.title, "Second revision")
    }

    func testSavedMusicSurvivesEditorCloseAndIsCopiedForReopening() throws {
        let song = directory.appending(path: "picked.m4a")
        let bytes = Data("test song".utf8)
        try bytes.write(to: song)
        let reel = session([try item()])
        reel.importMusic(from: song)
        let tempName = try XCTUnwrap(reel.musicFilename)
        let draft = try saved(reel)
        reel.close()
        XCTAssertFalse(StorageManager.fileExists(at: StorageManager.reelMusicURL(filename: tempName)))
        let reopened = session([])
        reopened.restoreDraft(draft, available: reel.items, in: directory)
        XCTAssertEqual(reopened.sound, .music)
        let working = StorageManager.reelMusicURL(filename: try XCTUnwrap(reopened.musicFilename))
        XCTAssertEqual(try Data(contentsOf: working), bytes)
        // Removing/replacing music in the editor and discarding cannot affect the saved song.
        reopened.setSound(.none)
        let again = session([])
        again.restoreDraft(draft, available: reel.items, in: directory)
        XCTAssertEqual(again.sound, .music)
        XCTAssertNotNil(again.musicFilename)
    }

    func testFailedSavePreservesPreviousManifestAndMusic() throws {
        let song = directory.appending(path: "picked.m4a")
        try Data("song".utf8).write(to: song)
        let reel = session([try item()])
        reel.importMusic(from: song)
        let draft = try saved(reel)
        var changed = draft
        changed.state.title = "Must not replace"
        XCTAssertThrowsError(try StorageManager.saveReelDraft(changed, musicSource: directory.appending(path: "missing.m4a"), in: directory))
        XCTAssertEqual(try StorageManager.loadReelDrafts(in: directory), [draft])
        let reopened = session([])
        reopened.restoreDraft(draft, available: reel.items, in: directory)
        XCTAssertEqual(reopened.sound, .music)
    }

    func testMissingClipsAreReportedWithoutChangingSavedDraft() throws {
        let a = try item(), b = try item()
        let reel = session([a,b])
        let draft = try saved(reel)
        let reopened = session([])
        reopened.restoreDraft(draft, available: [b], in: directory)
        XCTAssertEqual(reopened.items.map(\.clipID), [b.clipID])
        XCTAssertTrue(reopened.draftNotice?.contains("1 missing clip") == true)
        XCTAssertEqual(try StorageManager.loadReelDrafts(in: directory), [draft])
        let empty = session([])
        empty.restoreDraft(draft, available: [], in: directory)
        XCTAssertFalse(empty.canExport)
        XCTAssertNotNil(empty.draftNotice)
    }

    func testSlowMoChoiceSurvivesAndMissingVersionFallsBackWithNotice() throws {
        let original = try item(), slow = try item()
        let clip = ReelItem(clipID: original.clipID, gameID: original.gameID, gameTitle: "Eagles", gameDate: .now,
                            startSeconds: 0, clipFilename: original.clipFilename, duration: 4,
                            slowMoFilename: slow.clipFilename, slowMoDuration: 6)
        let reel = session([clip])
        reel.setSlowMo(true, for: clip.id)
        let draft = try saved(reel)
        let restored = session([])
        restored.restoreDraft(draft, available: [clip], in: directory)
        XCTAssertTrue(try XCTUnwrap(restored.items.first).usesSlowMo)
        let missing = session([])
        missing.restoreDraft(draft, available: [original], in: directory)
        XCTAssertFalse(try XCTUnwrap(missing.items.first).usesSlowMo)
        XCTAssertTrue(missing.draftNotice?.contains("slow-motion") == true)
    }

    func testDeletingDraftRemovesOnlyItsManifestAndMusic() throws {
        let song = directory.appending(path: "picked.m4a")
        try Data("song".utf8).write(to: song)
        let clip = try item()
        let reel = session([clip]); reel.importMusic(from: song)
        let draft = try saved(reel)
        let other = session([clip]); other.title = "Other draft"
        XCTAssertTrue(other.saveDraft(in: directory))
        try StorageManager.deleteReelDraft(draft, in: directory)
        XCTAssertTrue(StorageManager.fileExists(at: clip.source))
        XCTAssertEqual(try StorageManager.loadReelDrafts(in: directory).map(\.id), [other.draftID])
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(names.contains(where: { $0.hasPrefix("music-") }))
        XCTAssertTrue(names.contains("picked.m4a"))
    }

    func testUnreadableOrFutureDraftIsPreserved() throws {
        let reel = session([try item()])
        var draft = try saved(reel)
        draft.version = 99
        let file = directory.appending(path: draft.id.uuidString + ".json")
        let bytes = try JSONEncoder().encode(draft)
        try bytes.write(to: file)
        XCTAssertThrowsError(try StorageManager.loadReelDrafts(in: directory))
        XCTAssertFalse(reel.saveDraft(in: directory))
        XCTAssertNotNil(reel.draftError)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testMissingMusicAndOrganizerAreReported() throws {
        let reel = session([try item()])
        var draft = try saved(reel)
        draft.state.sound = "music"
        draft.state.musicFilename = "music-missing.m4a"
        draft.state.endCard = UUID().uuidString
        let restored = session([])
        restored.restoreDraft(draft, available: reel.items, in: directory)
        XCTAssertEqual(restored.sound, .clipAudio)
        XCTAssertEqual(restored.endCardChoice, .none)
        XCTAssertTrue(restored.draftNotice?.contains("music is unavailable") == true)
        XCTAssertTrue(restored.draftNotice?.contains("end card is unavailable") == true)
    }
}
