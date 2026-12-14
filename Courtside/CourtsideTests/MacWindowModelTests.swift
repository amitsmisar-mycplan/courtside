import AVFoundation
import SwiftData
import SwiftUI
import UIKit
import XCTest
@testable import Courtside

/// The Mac window of decision 0040: chosen only on the Mac, a test library apart from the founder's, drag and drop
/// through the import copy, marking with M or the Mark button, and shortcuts that leave text fields alone.
/// Real files in the test library; every one is removed afterwards.
@MainActor
final class MacWindowModelTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var sources: URL!

    override func setUp() async throws {
        container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                       Organizer.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        StorageManager.prepareDirectories()
        // The videos "in Finder" that get dropped: outside the library, and left where they are.
        sources = (StorageManager.testLibraryRoot ?? FileManager.default.temporaryDirectory)
            .appending(path: "DropSources-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        for game in (try? context.fetch(FetchDescriptor<Game>())) ?? [] {
            StorageManager.deleteGame(game, in: context)
        }
        try? FileManager.default.removeItem(at: sources)
    }

    // MARK: Layout

    func testTheSplitWindowIsMacOnly() {
        #if targetEnvironment(macCatalyst)
        XCTAssertTrue(Platform.usesSplitWindow)
        #else
        XCTAssertFalse(Platform.usesSplitWindow, "the phone keeps its pushed screens")
        #endif
    }

    // MARK: Test library (step 0)

    /// The suite runs inside the Mac app, so without its own library it would open the founder's games.
    func testMacTestsNeverSeeTheRealLibrary() throws {
        #if targetEnvironment(macCatalyst)
        let root = try XCTUnwrap(StorageManager.testLibraryRoot, "Mac test runs get a library of their own")
        let realDocuments = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].standardizedFileURL.path
        let realCaches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].standardizedFileURL.path
        for directory in [StorageManager.gamesDirectory, StorageManager.clipsDirectory, StorageManager.organizersDirectory,
                          StorageManager.thumbnailsDirectory, StorageManager.momentScansDirectory,
                          StorageManager.motionScansDirectory, StorageManager.exportsDirectory, StorageManager.reelMusicDirectory] {
            let path = directory.standardizedFileURL.path
            XCTAssertTrue(path.hasPrefix(root.standardizedFileURL.path), path)
            XCTAssertFalse(path.hasPrefix(realDocuments + "/"), "never the real Documents: \(path)")
            XCTAssertFalse(path.hasPrefix(realCaches + "/"), "never the real Caches: \(path)")
        }
        // The app's own database is in memory too, so it starts with no games at all.
        let configuration = AppEnvironment.libraryConfiguration
        XCTAssertTrue(configuration.isStoredInMemoryOnly)
        let appStore = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                          Organizer.self, configurations: configuration)
        XCTAssertEqual(try appStore.mainContext.fetchCount(FetchDescriptor<Game>()), 0, "no real game is visible")
        #else
        XCTAssertNil(StorageManager.testLibraryRoot, "the phone's tests run on a throwaway Simulator, as before")
        XCTAssertFalse(AppEnvironment.libraryConfiguration.isStoredInMemoryOnly)
        #endif
    }

    // MARK: Drag and drop

    private func makeSource(_ name: String, seconds: Int = 3) async throws -> URL {
        let url = sources.appending(path: name)
        try await TestMedia.makeVideo(at: url, seconds: seconds, fps: 30, withTone: false)
        return url
    }

    func testDroppedVideosBecomeNewGamesThroughTheImportCopy() async throws {
        let first = try await makeSource("Game 1.mov")
        let second = try await makeSource("Game 2.mov", seconds: 4)
        let notes = sources.appending(path: "notes.txt")
        try Data("not a video".utf8).write(to: notes)
        let workspace = MacWorkspace(context: context)

        XCTAssertTrue(workspace.importFiles([first, notes, second]))
        XCTAssertEqual(workspace.imports.batchCount, 2, "only the videos are queued")
        await workspace.imports.waitUntilDone()

        XCTAssertTrue(workspace.imports.failures.isEmpty, "\(workspace.imports.failures.map(\.message))")
        let games = try context.fetch(FetchDescriptor<Game>()).sorted { $0.durationSeconds < $1.durationSeconds }
        XCTAssertEqual(games.count, 2, "one new game per video")
        for (game, source) in zip(games, [first, second]) {
            XCTAssertEqual(game.source, .imported)
            XCTAssertEqual(game.parts.count, 1)
            let copy = StorageManager.videoURL(for: try XCTUnwrap(game.orderedParts.first))
            XCTAssertTrue(copy.path.hasPrefix(StorageManager.gamesDirectory.path), "copied into the library")
            XCTAssertEqual(StorageManager.fileSize(at: copy), StorageManager.fileSize(at: source))
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "copy, never move: the dropped file stays")
        }
        XCTAssertNotNil(workspace.imports.lastNewGame)
    }

    func testDroppingOnAGameAddsItsNextPart() async throws {
        let workspace = MacWorkspace(context: context)
        workspace.importFiles([try await makeSource("First half.mov")])
        await workspace.imports.waitUntilDone()
        let game = try XCTUnwrap(try context.fetch(FetchDescriptor<Game>()).first)

        let secondHalf = try await makeSource("Second half.mov", seconds: 4)
        let overtime = try await makeSource("Overtime.mov", seconds: 2)
        XCTAssertTrue(workspace.importFiles([secondHalf, overtime], addingTo: game))
        await workspace.imports.waitUntilDone()

        XCTAssertTrue(workspace.imports.failures.isEmpty, "\(workspace.imports.failures.map(\.message))")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Game>()), 1, "no new game")
        XCTAssertEqual(game.orderedParts.map(\.index), [0, 1, 2], "parts in the order dropped")
        XCTAssertEqual(game.orderedParts[1].durationSeconds, 4, accuracy: 0.2)
        XCTAssertEqual(game.orderedParts[2].durationSeconds, 2, accuracy: 0.2)
    }

    func testCancelStopsTheBatch() async throws {
        let workspace = MacWorkspace(context: context)
        let videos = [try await makeSource("A.mov"), try await makeSource("B.mov")]
        workspace.importFiles(videos)
        workspace.imports.cancel()
        await workspace.imports.waitUntilDone()
        XCTAssertFalse(workspace.imports.isImporting)
        XCTAssertLessThanOrEqual(try context.fetchCount(FetchDescriptor<Game>()), 1, "the rest are dropped")
        let partials = try FileManager.default.contentsOfDirectory(atPath: StorageManager.gamesDirectory.path)
            .filter { $0.contains(".partial") }
        XCTAssertEqual(partials, [], "a stopped copy leaves nothing behind")
    }

    func testSidebarSearch() {
        let edison = Game(label: "", recordedAt: .now, videoFilename: "a.mov", durationSeconds: 1, source: .imported, videoFileSize: 1)
        edison.opponent = "Edison"
        edison.tournament = "Northwood Classic"
        let lakers = Game(label: "", recordedAt: .now, videoFilename: "b.mov", durationSeconds: 1, source: .imported, videoFileSize: 1)
        lakers.opponent = "Lakers"
        XCTAssertEqual(MacWorkspace.games([edison, lakers], matching: "").count, 2)
        XCTAssertEqual(MacWorkspace.games([edison, lakers], matching: "edis").map(\.opponent), ["Edison"])
        XCTAssertEqual(MacWorkspace.games([edison, lakers], matching: "northwood").map(\.opponent), ["Edison"])
        XCTAssertEqual(MacWorkspace.games([edison, lakers], matching: "zzz").count, 0)
    }

    // MARK: Marking

    /// M and the Mark button go through the phone's MarkingSession: the same Mark row, the same 2-second guard,
    /// the same Undo.
    func testTheMKeyAndMarkButtonMakeThePhonesMark() async throws {
        let workspace = MacWorkspace(context: context)
        workspace.importFiles([try await makeSource("Game.mov", seconds: 8)])
        await workspace.imports.waitUntilDone()
        let game = try XCTUnwrap(try context.fetch(FetchDescriptor<Game>()).first)
        let part = try XCTUnwrap(game.orderedParts.first)
        game.isProcessed = true

        var clock: CFTimeInterval = 1_000
        let session = MacGameSession(game: game, context: context, clock: { clock })
        defer { session.tearDown() }
        XCTAssertTrue(session.part === part)

        session.perform(.mark)  // the M key
        XCTAssertEqual(game.marks.count, 1)
        clock += 1
        session.perform(.mark)
        XCTAssertEqual(game.marks.count, 1, "the 2-second guard")
        clock += 1.5
        XCTAssertTrue(session.mark())  // the Mark button
        XCTAssertEqual(game.marks.count, 2)

        // A phone mark at the same moment, for comparison.
        clock += 3
        let phone = MarkingSession(game: game, part: part, context: context, clock: { clock })
        defer { phone.tearDown() }
        XCTAssertTrue(phone.placeMark())

        let marks = game.marks
        XCTAssertEqual(marks.count, 3)
        for mark in marks {
            XCTAssertTrue(mark.part === part)
            XCTAssertTrue(mark.game === game)
            XCTAssertEqual(mark.offsetSeconds, 0, accuracy: 0.5, "at the playhead, which hasn't moved")
            XCTAssertFalse(mark.isExtracted)
        }
        XCTAssertFalse(game.isProcessed, "a new mark means clips to make")
        XCTAssertEqual(game.extractableMarks.count, 3)

        XCTAssertTrue(session.canUndoMark)
        session.perform(.undoMark)
        XCTAssertEqual(game.marks.count, 2)
        session.undoMark()
        XCTAssertEqual(game.marks.count, 1, "only the phone's mark is left")
        XCTAssertFalse(session.canUndoMark)
    }

    func testStepShortcutsMoveThePlayhead() async throws {
        let workspace = MacWorkspace(context: context)
        workspace.importFiles([try await makeSource("Game.mov", seconds: 12)])
        await workspace.imports.waitUntilDone()
        let game = try XCTUnwrap(try context.fetch(FetchDescriptor<Game>()).first)
        let session = MacGameSession(game: game, context: context)
        defer { session.tearDown() }
        let marking = try XCTUnwrap(session.marking)

        session.perform(.forward5)
        XCTAssertEqual(marking.currentTime, 5, accuracy: 0.01)
        session.perform(.forward1)
        XCTAssertEqual(marking.currentTime, 6, accuracy: 0.01)
        session.perform(.back1)
        session.perform(.back5)
        XCTAssertEqual(marking.currentTime, 0, accuracy: 0.01)
        session.perform(.back5)
        XCTAssertEqual(marking.currentTime, 0, accuracy: 0.01, "never before the start")
    }

    // MARK: Shortcuts

    func testShortcutKeysMatchTheSpec() {
        XCTAssertEqual(MacShortcut.playPause.key, .space)
        XCTAssertEqual(MacShortcut.mark.key, KeyEquivalent("m"))
        XCTAssertEqual(MacShortcut.mark.modifiers, [])
        XCTAssertEqual(MacShortcut.back5.key, .leftArrow)
        XCTAssertEqual(MacShortcut.forward5.key, .rightArrow)
        XCTAssertEqual(MacShortcut.back1.modifiers, .shift)
        XCTAssertEqual(MacShortcut.forward1.modifiers, .shift)
        XCTAssertEqual(MacShortcut.back5.stepSeconds, -5)
        XCTAssertEqual(MacShortcut.forward1.stepSeconds, 1)
        XCTAssertEqual(MacShortcut.undoMark.key, KeyEquivalent("z"))
        XCTAssertEqual(MacShortcut.undoMark.modifiers, .command)
        XCTAssertEqual(MacShortcut.acceptMoment.key, KeyEquivalent("a"))
        XCTAssertEqual(MacShortcut.dismissMoment.key, KeyEquivalent("d"))
        XCTAssertEqual(MacShortcut.importGame.key, KeyEquivalent("i"))
        XCTAssertEqual(MacShortcut.importGame.modifiers, .command)
    }

    func testShortcutsAreIgnoredWhileATextFieldIsEdited() {
        let center = NotificationCenter()
        let monitor = TextEditingMonitor(center: center)
        let field = UITextField()
        XCTAssertFalse(monitor.isEditing)
        XCTAssertTrue(MacShortcut.allCases.allSatisfy { $0.isActive(whileEditingText: monitor.isEditing) })

        center.post(name: UITextField.textDidBeginEditingNotification, object: field)
        XCTAssertTrue(monitor.isEditing)
        let active = MacShortcut.allCases.filter { $0.isActive(whileEditingText: monitor.isEditing) }
        XCTAssertEqual(active, [.importGame], "typing an m, a space or an arrow edits the text; nothing marks or seeks")

        let notes = UITextView()
        center.post(name: UITextView.textDidBeginEditingNotification, object: notes)
        center.post(name: UITextField.textDidEndEditingNotification, object: field)
        XCTAssertTrue(monitor.isEditing, "still typing in the text view")
        center.post(name: UITextView.textDidEndEditingNotification, object: notes)
        XCTAssertFalse(monitor.isEditing)
        XCTAssertTrue(MacShortcut.allCases.allSatisfy { $0.isActive(whileEditingText: monitor.isEditing) })
    }

    /// The shared monitor sees a real text field gain and lose the keyboard.
    func testTheMonitorSeesARealTextField() throws {
        let monitor = TextEditingMonitor.shared
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 100, height: 30))
        window.addSubview(field)
        defer { field.removeFromSuperview() }
        guard field.becomeFirstResponder() else { throw XCTSkip("the window can't take the keyboard here") }
        XCTAssertTrue(monitor.isEditing)
        field.resignFirstResponder()
        XCTAssertFalse(monitor.isEditing)
    }
}
