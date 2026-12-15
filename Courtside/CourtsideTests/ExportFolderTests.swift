import AVFoundation
import XCTest
@testable import Courtside

private final class SavingPhotos: PhotoLibrarySaving, @unchecked Sendable {
    var saved = 0
    func requestAddAccess() async -> PhotoAccess { .granted }
    func saveVideo(at url: URL) async throws { saved += 1 }
}

private final class NoSharer: FileSharing {
    var shared = 0
    func share(_ url: URL) async { shared += 1 }
}

/// The Mac's Export to Folder and the 16:9 reel default (decision 0041). Every folder is a temporary one
/// made here, with its own settings: nothing is written to the real ~/Movies or the real library.
@MainActor
final class ExportFolderTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suiteName = ""
    private var files: [URL] = []
    private var clipIDs: [UUID] = []

    override func setUp() async throws {
        StorageManager.prepareDirectories()
        root = FileManager.default.temporaryDirectory.appending(path: "ExportFolderTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "ExportFolderTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        clipIDs.forEach(StorageManager.removeExports(forClipID:))
        clipIDs.forEach(StorageManager.removeMotionScans(forClipID:))
        defaults.removePersistentDomain(forName: suiteName)
    }

    // MARK: Helpers

    private func folder() throws -> ExportFolder {
        let folder = ExportFolder(defaults: defaults)
        try folder.choose(root)
        return folder
    }

    private func contents(_ url: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))) ?? []).sorted()
    }

    private func temporaryExports(of id: UUID) -> [String] {
        contents(StorageManager.exportsDirectory).filter { $0.hasPrefix(id.uuidString) }
    }

    /// A small real video in the app's Clips folder.
    private func makeClipFile(seconds: Int = 1) async throws -> URL {
        let url = StorageManager.clipURL(filename: "foldertest-\(UUID().uuidString).mov")
        files.append(url)
        try await TestMedia.makeVideo(at: url, seconds: seconds, fps: 30, gray: 120, withTone: false)
        return url
    }

    private func item(_ source: URL, name: String = "Eagles vs Lakers - 0.04 to 0.17") -> FolderExportSession.Item {
        let id = UUID()
        clipIDs.append(id)
        return FolderExportSession.Item(clipID: id, source: source, label: nil, folderName: "Eagles vs Lakers 2026-11-01", filename: name)
    }

    /// A render that writes a stand-in file, so the test can follow the files without waiting on video.
    private static let fakeRender: FolderExportSession.Render = { _, destination, progress in
        try Data("rendered".utf8).write(to: destination)
        progress(1)
    }

    // MARK: Names

    func testNamesAreReadableAndSafeForFinder() {
        XCTAssertEqual(ExportFolder.sanitize("Eagles/Lakers: Final", fallback: "x"), "Eagles-Lakers- Final")
        XCTAssertEqual(ExportFolder.sanitize("  ..hidden\nname  ", fallback: "x"), "hidden name")
        XCTAssertEqual(ExportFolder.sanitize("   ", fallback: "Clip"), "Clip")
        XCTAssertEqual(ExportFolder.sanitize(String(repeating: "a", count: 300), fallback: "x").count, 120)

        XCTAssertEqual(ExportFolder.time(724), "12.04")
        XCTAssertEqual(ExportFolder.time(3723.9), "1.02.03")
        XCTAssertEqual(ExportFolder.clipName(gameTitle: "Eagles vs Lakers", partTitle: "Part 2", start: 724, end: 739),
                       "Eagles vs Lakers - Part 2 - 12.04 to 12.19")
        XCTAssertEqual(ExportFolder.clipName(gameTitle: "Eagles vs Lakers", partTitle: nil, start: 4, end: 17, slowMo: true),
                       "Eagles vs Lakers - 0.04 to 0.17 - Slow Mo")

        var parts = DateComponents()
        parts.year = 2026; parts.month = 11; parts.day = 1; parts.hour = 12
        let date = Calendar(identifier: .gregorian).date(from: parts)!
        XCTAssertEqual(ExportFolder.gameFolderName(title: "vs Huntington: Beach", date: date), "vs Huntington- Beach 2026-11-01")
        XCTAssertEqual(ExportFolder.reelName(title: "", fallback: "Recap"), "Recap")
    }

    func testAnExistingFileIsNeverReplaced() throws {
        let source = root.appending(path: "source.mov")
        try Data("one".utf8).write(to: source)
        let target = root.appending(path: "Game", directoryHint: .isDirectory)
        let first = try ExportFolder.place(source, named: "Clip", in: target)
        try Data("two".utf8).write(to: source)
        let second = try ExportFolder.place(source, named: "Clip", in: target)
        let third = try ExportFolder.place(source, named: "Clip", in: target)
        XCTAssertEqual([first, second, third].map(\.lastPathComponent), ["Clip.mov", "Clip 2.mov", "Clip 3.mov"])
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "one", "The first file was left as it was")
        XCTAssertEqual(contents(target), ["Clip 2.mov", "Clip 3.mov", "Clip.mov"], "No hidden partial files are left")
    }

    // MARK: The folder

    func testTheChosenFolderIsKeptAsABookmark() throws {
        let folder = ExportFolder(defaults: defaults)
        XCTAssertEqual(folder.status(), .needsChoice(.notChosen))
        try folder.choose(root)
        XCTAssertNotNil(defaults.data(forKey: ExportFolder.bookmarkKey), "Kept in settings as a bookmark, not a path")
        guard case .ready(let url) = ExportFolder(defaults: defaults).status() else { return XCTFail("Expected the folder") }
        XCTAssertEqual(url.standardizedFileURL.resolvingSymlinksInPath().path(), root.standardizedFileURL.resolvingSymlinksInPath().path())
    }

    func testAStaleOrLostFolderAsksAgain() throws {
        // Unreadable data.
        defaults.set(Data("not a bookmark".utf8), forKey: ExportFolder.bookmarkKey)
        XCTAssertEqual(ExportFolder(defaults: defaults).status(), .needsChoice(.unreadable))

        // Moved: the bookmark finds it where it went (and is saved again), or asks again. Never ready
        // at the old place.
        let folder = try self.folder()
        let moved = root.deletingLastPathComponent().appending(path: "Moved-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: root, to: moved)
        defer { try? FileManager.default.moveItem(at: moved, to: root) }
        switch folder.status() {
        case .ready(let url):
            XCTAssertEqual(url.lastPathComponent, moved.lastPathComponent)
        case .needsChoice(let problem):
            XCTAssertNotEqual(problem, .notChosen)
        }

        // Deleted: asks again.
        try FileManager.default.removeItem(at: moved)
        guard case .needsChoice(let problem) = folder.status() else { return XCTFail("A deleted folder must ask again") }
        XCTAssertNotEqual(problem, .notChosen)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    // MARK: Exporting clips

    func testAnExportLandsInTheGamesFolderAndItsTemporaryFileGoes() async throws {
        let source = try await makeClipFile()
        let item = item(source)
        let session = FolderExportSession(items: [item], watermark: true, folder: try folder(), freeSpace: { _ in .max })
        XCTAssertTrue(session.canStart)
        session.start()
        await session.finish()

        XCTAssertEqual(session.phase, .finished)
        let game = root.appending(path: item.folderName, directoryHint: .isDirectory)
        XCTAssertEqual(contents(game), ["\(item.filename).mov"])
        XCTAssertEqual(session.revealFolder?.lastPathComponent, item.folderName)
        XCTAssertTrue(temporaryExports(of: item.clipID).isEmpty, "The render in tmp/Exports is removed after the copy")
        // A real render with the mark: a playable video, not the clip copied as it was.
        let exported = game.appending(path: "\(item.filename).mov")
        XCTAssertNotEqual(StorageManager.fileSize(at: exported), StorageManager.fileSize(at: source))
        let tracks = try await AVURLAsset(url: exported).loadTracks(withMediaType: .video)
        XCTAssertEqual(tracks.count, 1)
        XCTAssertTrue(StorageManager.fileExists(at: source), "The clip itself is untouched")

        // Again: a second file beside the first, never over it.
        session.start()
        await session.finish()
        XCTAssertEqual(contents(game), ["\(item.filename) 2.mov", "\(item.filename).mov"])
    }

    func testACancelledExportLeavesNothing() async throws {
        let first = item(try await makeClipFile(), name: "First")
        let second = item(try await makeClipFile(), name: "Second")
        var renders = 0
        let session = FolderExportSession(items: [first, second], watermark: true, folder: try folder(), freeSpace: { _ in .max }) { _, destination, _ in
            renders += 1
            try Data("rendered".utf8).write(to: destination)
            // The second render waits to be cancelled, after the first file was copied in.
            if renders == 2 {
                while true {
                    try await Task.sleep(for: .milliseconds(10))
                }
            }
        }
        session.start()
        while session.exported.count < 1 || renders < 2 {
            try await Task.sleep(for: .milliseconds(10))
        }
        session.cancel()
        await session.finish()

        XCTAssertEqual(session.phase, .cancelled)
        XCTAssertTrue(session.exported.isEmpty)
        XCTAssertEqual(contents(root), [], "The copied file and the game's new folder are removed")
        XCTAssertTrue(temporaryExports(of: first.clipID).isEmpty)
        XCTAssertTrue(temporaryExports(of: second.clipID).isEmpty)
    }

    func testNotEnoughSpaceRefusesBeforeMakingAnything() async throws {
        let item = item(try await makeClipFile())
        var rendered = false
        let session = FolderExportSession(items: [item], watermark: true, folder: try folder(), freeSpace: { _ in 1_000 }) { _, _, _ in
            rendered = true
        }
        session.start()
        await session.finish()

        guard case .failed(let message) = session.phase else { return XCTFail("Expected a refusal") }
        XCTAssertTrue(message.contains("isn't enough space"), message)
        XCTAssertFalse(rendered)
        XCTAssertEqual(contents(root), [])
    }

    func testNoFolderNoExport() async throws {
        let session = FolderExportSession(items: [item(try await makeClipFile())], folder: ExportFolder(defaults: defaults),
                                          render: Self.fakeRender)
        XCTAssertEqual(session.folderStatus, .needsChoice(.notChosen))
        XCTAssertFalse(session.canStart)
        session.start()
        XCTAssertEqual(session.phase, .ready)
        session.chooseFolder(root)
        XCTAssertTrue(session.canStart)
    }

    // MARK: Reels

    func testAReelExportsIntoItsGamesFolder() async throws {
        let filename = "foldertest-\(UUID().uuidString).mov"
        let url = StorageManager.clipURL(filename: filename)
        files.append(url)
        try await TestMedia.makeVideo(at: url, seconds: 1, fps: 30, gray: 120, withTone: false)
        let id = UUID()
        clipIDs.append(id)
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let item = ReelItem(clipID: id, gameID: UUID(), gameTitle: "Eagles vs Lakers", gameDate: date, startSeconds: 0,
                            clipFilename: filename, duration: 1)
        let photos = SavingPhotos(), sharer = NoSharer()
        let reel = ReelSession(kind: .game, items: [item], photos: photos, sharer: sharer, folder: try folder(), freeSpace: { _ in .max })
        reel.showsTitle = false
        reel.exportToFolder()
        await reel.finish()

        guard case .exported(let file) = reel.phase else { return XCTFail("Expected the reel in the folder, got \(reel.phase)") }
        XCTAssertEqual(file.lastPathComponent, "Reel.mov")
        XCTAssertEqual(file.deletingLastPathComponent().lastPathComponent, ExportFolder.gameFolderName(title: "Eagles vs Lakers", date: date))
        XCTAssertTrue(StorageManager.fileExists(at: file))
        XCTAssertFalse(contents(StorageManager.exportsDirectory).contains { $0.hasPrefix("reel-") }, "The temporary reel is removed")
        XCTAssertEqual(photos.saved, 0)
        XCTAssertEqual(sharer.shared, 0)
    }

    func testReelsOpenOn16By9AndRememberTheLastChoice() {
        XCTAssertEqual(ReelSettings.lastFormat(defaults: defaults), .wide, "16:9 until 9:16 is picked")
        let reel = ReelSession(kind: .game, items: [], rememberFormat: { ReelSettings.rememberFormat($0, defaults: self.defaults) })
        XCTAssertEqual(reel.format, .wide)
        reel.format = .tall
        XCTAssertEqual(ReelSettings.lastFormat(defaults: defaults), .tall)
        let next = ReelSession(kind: .recap, items: [], format: ReelSettings.lastFormat(defaults: defaults))
        XCTAssertEqual(next.format, .tall, "The next reel opens on the last choice")
    }

    // MARK: The phone

    func testThePhoneStillSavesToPhotosAndShares() async throws {
        XCTAssertEqual(Platform.exportsToFolder, Platform.isMac, "Only the Mac exports to a folder")

        let source = try await makeClipFile()
        let photos = SavingPhotos()
        let save = ClipExportSession(clipID: UUID(), source: source, photos: photos)
        save.export(.original)
        await save.finish()
        XCTAssertEqual(save.phase, .saved(.original))
        XCTAssertEqual(photos.saved, 1)

        let sharer = NoSharer()
        let share = ClipShareSession(clipID: UUID(), source: source, label: nil, sharer: sharer)
        share.start()
        await share.finish()
        XCTAssertEqual(share.phase, .finished)
        XCTAssertEqual(sharer.shared, 1)
        XCTAssertEqual(contents(root), [], "Neither touches a folder")
    }
}
