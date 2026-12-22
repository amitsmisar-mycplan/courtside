import AVFoundation
import XCTest
@testable import Courtside

/// The Mac's Vertical folder exports (decision 0042), and the shared framing they reuse leaving the
/// phone's Vertical and 9:16 reels unchanged. Every folder is a temporary one made here, with its own
/// settings: nothing is written to the real ~/Movies or the real library.
@MainActor
final class ExportFolderVerticalTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suiteName = ""
    private var files: [URL] = []
    private var clipIDs: [UUID] = []

    private nonisolated static let hd = CGSize(width: 1920, height: 1080)

    override func setUp() async throws {
        StorageManager.prepareDirectories()
        root = FileManager.default.temporaryDirectory.appending(path: "ExportFolderVerticalTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "ExportFolderVerticalTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        clipIDs.forEach(StorageManager.removeExports(forClipID:))
        clipIDs.forEach(StorageManager.removeMotionScans(forClipID:))
        LabelledExportCache.shared.removeAll()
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
    private func makeClipFile(size: CGSize = CGSize(width: 320, height: 180)) async throws -> URL {
        let url = StorageManager.clipURL(filename: "foldervertical-\(UUID().uuidString).mov")
        files.append(url)
        try await TestMedia.makeVideo(at: url, seconds: 1, fps: 30, size: size, gray: 120, withTone: false)
        return url
    }

    private func item(_ source: URL, name: String = "Eagles vs Lakers - 0.04 to 0.17", aim: [AimPath.Key]? = nil) -> FolderExportSession.Item {
        let id = UUID()
        clipIDs.append(id)
        return FolderExportSession.Item(clipID: id, source: source, label: nil, folderName: "Eagles vs Lakers 2026-11-01",
                                        filename: name, storedAim: aim)
    }

    private var gameFolder: URL { root.appending(path: "Eagles vs Lakers 2026-11-01", directoryHint: .isDirectory) }

    /// The action moving from the left third to the right third over two seconds.
    private nonisolated static let movingSamples = (0...8).map { MotionSample(time: Double($0) * 0.25, x: 0.2 + Double($0) * 0.075, y: 0.5) }

    /// A session with a stand-in render that records each plan, a fixed clip size, and `scan`. At
    /// Medium unless `zoom` says otherwise, as decision 0042's tests were written.
    private func session(
        _ items: [FolderExportSession.Item], format: FolderExportFormat, size: CGSize = hd, zoom: FramingPreset = .medium,
        freeSpace: @escaping (URL) -> Int64? = { _ in .max },
        scan: @escaping AutoFollowBatch.Scan = { _, _ in XCTFail("No scan expected"); return [] },
        plans: Recorder
    ) throws -> FolderExportSession {
        FolderExportSession(items: items, watermark: true, format: format, zoom: zoom, folder: try folder(), freeSpace: freeSpace,
                            render: { plan, destination, progress in
                                plans.plans.append(plan)
                                try Data("rendered".utf8).write(to: destination)
                                progress(1)
                            },
                            scan: scan, displaySize: { _ in size })
    }

    final class Recorder {
        var plans: [ExportPlan] = []
    }

    final class PhaseBox: @unchecked Sendable {
        weak var session: FolderExportSession?
        var phase: FolderExportSession.Phase?
    }

    // MARK: Format

    func testFormatStartsOriginalAndIsRemembered() throws {
        XCTAssertEqual(FolderExportSettings.lastFormat(defaults: defaults), .original, "Original until another is picked")
        let session = FolderExportSession(items: [], rememberFormat: { FolderExportSettings.rememberFormat($0, defaults: self.defaults) },
                                          folder: ExportFolder(defaults: defaults))
        XCTAssertEqual(session.format, .original)
        session.chooseFormat(.both)
        XCTAssertEqual(FolderExportSettings.lastFormat(defaults: defaults), .both)
        let next = FolderExportSession(items: [], format: FolderExportSettings.lastFormat(defaults: defaults), folder: ExportFolder(defaults: defaults))
        XCTAssertEqual(next.format, .both, "The next export opens on the last choice")
        XCTAssertEqual(FolderExportFormat.both.formats, [.original, .vertical])
    }

    // MARK: Vertical

    func testAVerticalFileLandsWithItsNameAt1080By1920() async throws {
        let source = try await makeClipFile()
        let item = item(source)
        let session = FolderExportSession(items: [item], watermark: true, format: .vertical, folder: try folder(), freeSpace: { _ in .max },
                                          scan: { _, _ in [] })
        XCTAssertEqual(session.fileCount, 1)
        session.start()
        await session.finish()

        XCTAssertEqual(session.phase, .finished)
        XCTAssertEqual(contents(gameFolder), ["\(item.filename) - Vertical.mov"])
        let size = try await SlowMoComposer.displaySize(of: gameFolder.appending(path: "\(item.filename) - Vertical.mov"))
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        XCTAssertTrue(temporaryExports(of: item.clipID).isEmpty, "The render in tmp/Exports is removed after the copy")
        XCTAssertTrue(StorageManager.fileExists(at: source), "The clip itself is untouched")
    }

    func testBothWritesTwoFilesPerClipAndCountsBothForSpace() async throws {
        let source = try await makeClipFile()
        let one = ExportFolder.estimatedSize(of: [source])
        let two = ExportFolder.estimatedSize(of: [source, source])
        XCTAssertLessThan(one, two)

        // Room for one file, not two: Original goes ahead, Both refuses before making anything.
        let plans = Recorder()
        let original = try session([item(source)], format: .original, freeSpace: { _ in one }, plans: plans)
        original.start()
        await original.finish()
        XCTAssertEqual(original.phase, .finished)
        let both = try session([item(source)], format: .both, freeSpace: { _ in one }, plans: plans)
        XCTAssertEqual(both.fileCount, 2)
        both.start()
        await both.finish()
        guard case .failed(let message) = both.phase else { return XCTFail("Expected a refusal, got \(both.phase)") }
        XCTAssertTrue(message.contains("isn't enough space"), message)
        XCTAssertEqual(plans.plans.count, 1, "Only the Original was made")

        try FileManager.default.removeItem(at: gameFolder)
        let clip = item(source, name: "Clip", aim: [AimPath.Key(time: 0, center: CGPoint(x: 0.3, y: 0.5))])
        let roomy = try session([clip], format: .both, plans: plans)
        roomy.start()
        await roomy.finish()
        XCTAssertEqual(roomy.phase, .finished)
        XCTAssertEqual(contents(gameFolder), ["Clip - Vertical.mov", "Clip.mov"])
        XCTAssertEqual(plans.plans.suffix(2).map(\.format), [.original, .vertical])

        // Again: numbered beside the first pair, never over them.
        roomy.start()
        await roomy.finish()
        XCTAssertEqual(contents(gameFolder), ["Clip - Vertical 2.mov", "Clip - Vertical.mov", "Clip 2.mov", "Clip.mov"])
    }

    func testAStoredAimIsUsedAtMedium() async throws {
        let keys = [AimPath.Key(time: 0, center: CGPoint(x: 0.25, y: 0.5)), AimPath.Key(time: 0.8, center: CGPoint(x: 0.7, y: 0.5))]
        let plans = Recorder()
        let session = try session([item(try await makeClipFile(), aim: keys)], format: .vertical, plans: plans)
        session.start()
        await session.finish()

        XCTAssertEqual(session.phase, .finished)
        let plan = try XCTUnwrap(plans.plans.first)
        XCTAssertEqual(plan.format, .vertical)
        XCTAssertEqual(plan.aimPath?.keys, keys, "The plan carries the stored points")
        XCTAssertEqual(try XCTUnwrap(plan.verticalFraming?.zoom), FramingPreset.medium.zoom(videoSize: Self.hd), accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(plan.verticalFraming?.center.x), 0.25, accuracy: 0.0001)
        XCTAssertTrue(session.centered.isEmpty)
    }

    func testStoredPointsAreReadOnTheExportedFilesTimeline() {
        let track = AimTrack(points: [AimPoint(time: 104, x: 0.3), AimPoint(time: 106, x: 0.6, y: 0.4)])
        XCTAssertEqual(track.fileKeys(on: AimTimeline(clipStart: 100)), [
            AimPath.Key(time: 4, center: CGPoint(x: 0.3, y: 0.5)), AimPath.Key(time: 6, center: CGPoint(x: 0.6, y: 0.4)),
        ])
    }

    func testAClipWithoutAimFollowsTheActionAndTheScanIsSaved() async throws {
        let source = try await makeClipFile()
        let item = item(source)
        let seen = PhaseBox()
        let plans = Recorder()
        let session = try session([item], format: .vertical, scan: { _, progress in
            await MainActor.run { seen.phase = seen.session?.phase }
            progress(0.5)
            return Self.movingSamples
        }, plans: plans)
        seen.session = session
        session.start()
        await session.finish()

        XCTAssertEqual(session.phase, .finished)
        XCTAssertEqual(seen.phase, .findingAction(clip: 1, count: 1, progress: 0), "Says it's finding the action, clip 1 of 1")
        let expected = AutoFollowBatch.following(Self.movingSamples, videoSize: Self.hd)
        let plan = try XCTUnwrap(plans.plans.first)
        XCTAssertNotNil(expected.aim, "The samples move, so the aim follows")
        XCTAssertEqual(plan.aimPath, expected.aim)
        XCTAssertEqual(plan.verticalFraming, expected.framing)
        XCTAssertEqual(StorageManager.loadMotionScan(forClipID: item.clipID, source: source), Self.movingSamples, "The scan is saved")

        // Next time the saved scan is used: no scan.
        let again = try self.session([item], format: .vertical, plans: plans)
        again.start()
        await again.finish()
        XCTAssertEqual(again.phase, .finished)
        XCTAssertEqual(plans.plans.last?.aimPath, expected.aim)
    }

    func testAFailedScanCentersThatClipAndSaysSo() async throws {
        struct ScanFailed: Error {}
        let plans = Recorder()
        let failing = item(try await makeClipFile(), name: "No Action")
        let session = try session([failing], format: .vertical, scan: { _, _ in throw ScanFailed() }, plans: plans)
        session.start()
        await session.finish()

        XCTAssertEqual(session.phase, .finished, "The export still finishes")
        XCTAssertEqual(session.centered, ["No Action"])
        let plan = try XCTUnwrap(plans.plans.first)
        XCTAssertNil(plan.aimPath)
        XCTAssertEqual(plan.verticalFraming?.center, CGPoint(x: 0.5, y: 0.5))
        XCTAssertNil(StorageManager.loadMotionScan(forClipID: failing.clipID, source: failing.source), "Nothing saved for a failed scan")
    }

    func testAPortraitClipIsFitted() async throws {
        let plans = Recorder()
        let session = try session([item(try await makeClipFile())], format: .vertical, size: CGSize(width: 1080, height: 1920), plans: plans)
        session.start()
        await session.finish()

        XCTAssertEqual(session.phase, .finished)
        let plan = try XCTUnwrap(plans.plans.first)
        XCTAssertEqual(plan.format, .vertical)
        XCTAssertNil(plan.verticalFraming, "Fitted, as the phone's Vertical does for a portrait clip")
        XCTAssertNil(plan.aimPath)
    }

    func testCancelLeavesNothing() async throws {
        // Cancelled while rendering the Vertical, after the Original was copied in.
        let first = item(try await makeClipFile(), name: "First", aim: [AimPath.Key(time: 0, center: CGPoint(x: 0.5, y: 0.5))])
        var renders = 0
        let session = FolderExportSession(items: [first], watermark: true, format: .both, folder: try folder(), freeSpace: { _ in .max },
                                          render: { _, destination, _ in
                                              renders += 1
                                              try Data("rendered".utf8).write(to: destination)
                                              if renders == 2 {
                                                  while true { try await Task.sleep(for: .milliseconds(10)) }
                                              }
                                          }, displaySize: { _ in Self.hd })
        session.start()
        while session.exported.count < 1 || renders < 2 {
            try await Task.sleep(for: .milliseconds(10))
        }
        session.cancel()
        await session.finish()
        XCTAssertEqual(session.phase, .cancelled)
        XCTAssertEqual(contents(root), [], "The copied Original and the game's new folder are removed")
        XCTAssertTrue(temporaryExports(of: first.clipID).isEmpty)

        // Cancelled while finding the action: nothing was made.
        let second = item(try await makeClipFile(), name: "Second")
        let scanning = FolderExportSession(items: [second], format: .vertical, folder: try folder(), freeSpace: { _ in .max },
                                           render: { _, _, _ in XCTFail("Nothing is rendered") },
                                           scan: { _, _ in
                                               while true { try await Task.sleep(for: .milliseconds(10)) }
                                           }, displaySize: { _ in Self.hd })
        scanning.start()
        while true {
            if case .findingAction = scanning.phase { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        scanning.cancel()
        await scanning.finish()
        XCTAssertEqual(scanning.phase, .cancelled)
        XCTAssertEqual(contents(root), [])
    }

    func testTheCacheKeySeparatesFormats() async throws {
        let source = try await makeClipFile()
        let clip = item(source, aim: [AimPath.Key(time: 0, center: CGPoint(x: 0.4, y: 0.5))])
        let plans = Recorder()
        let session = try session([clip], format: .vertical, plans: plans)
        let original = session.plan(for: clip)
        let vertical = session.plan(for: clip, format: .vertical, framed: AutoFollowBatch.stored(clip.storedAim!, videoSize: Self.hd))
        let originalKey = session.cacheKey(for: clip, plan: original)
        let verticalKey = session.cacheKey(for: clip, plan: vertical)
        XCTAssertNotEqual(originalKey, verticalKey)
        XCTAssertNotEqual(originalKey.slot, verticalKey.slot)

        // A cached Original is never handed out as the Vertical: the Vertical is rendered.
        let cached = StorageManager.makeExportURL(clipID: clip.clipID, format: .original)
        try Data("original".utf8).write(to: cached)
        LabelledExportCache.shared.store(cached, for: originalKey)
        session.start()
        await session.finish()
        XCTAssertEqual(plans.plans.map(\.format), [.vertical])
        XCTAssertEqual(try String(contentsOf: gameFolder.appending(path: "\(clip.filename) - Vertical.mov"), encoding: .utf8), "rendered")
    }

    func testVerticalNamesFit() {
        XCTAssertEqual(ExportFolder.fileName("Clip", format: .original), "Clip")
        XCTAssertEqual(ExportFolder.fileName("Clip", format: .vertical), "Clip - Vertical")
        let long = ExportFolder.fileName(String(repeating: "a", count: 120), format: .vertical)
        XCTAssertEqual(long.count, 120)
        XCTAssertTrue(long.hasSuffix(" - Vertical"))
    }

    // MARK: Zoom (decision 0043)

    func testZoomStartsWideAndIsRemembered() throws {
        XCTAssertEqual(FolderExportSettings.lastZoom(defaults: defaults), .wide, "Wide until another is picked")
        let session = FolderExportSession(items: [], rememberZoom: { FolderExportSettings.rememberZoom($0, defaults: self.defaults) },
                                          folder: ExportFolder(defaults: defaults))
        XCTAssertEqual(session.zoom, .wide)
        session.chooseZoom(.tight)
        XCTAssertEqual(session.zoom, .tight)
        XCTAssertEqual(FolderExportSettings.lastZoom(defaults: defaults), .tight)
        let next = FolderExportSession(items: [], zoom: FolderExportSettings.lastZoom(defaults: defaults), folder: ExportFolder(defaults: defaults))
        XCTAssertEqual(next.zoom, .tight, "The next export opens on the last choice")
    }

    func testTheZoomMattersOnlyWhenVerticalIsMade() {
        let session = FolderExportSession(items: [], format: .original, folder: ExportFolder(defaults: defaults))
        XCTAssertFalse(session.makesVertical)
        session.chooseFormat(.both)
        XCTAssertTrue(session.makesVertical)
    }

    func testTheChosenZoomReachesAStoredAimPlan() async throws {
        let keys = [AimPath.Key(time: 0, center: CGPoint(x: 0.4, y: 0.5)), AimPath.Key(time: 0.8, center: CGPoint(x: 0.6, y: 0.5))]
        for preset in FramingPreset.allCases {
            let plans = Recorder()
            let session = try session([item(try await makeClipFile(), aim: keys)], format: .vertical, zoom: preset, plans: plans)
            session.start()
            await session.finish()
            let plan = try XCTUnwrap(plans.plans.first)
            XCTAssertEqual(try XCTUnwrap(plan.verticalFraming?.zoom), preset.zoom(videoSize: Self.hd), accuracy: 0.0001, preset.title)
            XCTAssertEqual(plan.aimPath?.keys, keys, "Stored points are kept at every zoom")
        }
    }

    func testTheChosenZoomReachesAFollowingPlan() async throws {
        let plans = Recorder()
        let session = try session([item(try await makeClipFile())], format: .vertical, zoom: .wide,
                                  scan: { _, _ in Self.movingSamples }, plans: plans)
        session.start()
        await session.finish()

        let plan = try XCTUnwrap(plans.plans.first)
        let zoom = FramingPreset.wide.zoom(videoSize: Self.hd)
        XCTAssertEqual(try XCTUnwrap(plan.verticalFraming?.zoom), zoom, accuracy: 0.0001)
        XCTAssertEqual(plan.aimPath, AimPath(keys: AutoAim.keys(from: Self.movingSamples, zoom: zoom, videoSize: Self.hd)),
                       "The action is followed at the chosen zoom")
        XCTAssertLessThan(zoom, FramingPreset.medium.zoom(videoSize: Self.hd), "Wide keeps more of the width than Medium")
    }

    /// A clip that can't zoom as far as the export's choice uses the closest wider zoom it allows.
    func testAClipThatCantZoomThatFarUsesTheClosestWiderZoom() async throws {
        let small = CGSize(width: 1280, height: 720)
        XCTAssertFalse(FramingPreset.distinct(videoSize: small).contains(.tight), "720p can't zoom past Medium")
        let closest = FramingPreset.closest(to: .tight, videoSize: small)
        XCTAssertEqual(FramingPreset.closest(to: .wide, videoSize: small), .wide)

        let plans = Recorder()
        let session = try session([item(try await makeClipFile(), aim: [AimPath.Key(time: 0, center: CGPoint(x: 0.5, y: 0.5))])],
                                  format: .vertical, size: small, zoom: .tight, plans: plans)
        session.start()
        await session.finish()
        let plan = try XCTUnwrap(plans.plans.first)
        XCTAssertEqual(try XCTUnwrap(plan.verticalFraming?.zoom), closest.zoom(videoSize: small), accuracy: 0.0001)
    }

    // MARK: The phone and reels are unchanged

    /// The phone's Vertical of a clip with stored points: the plan the session made before the shared
    /// helper, worked out here by hand, and the same one the Mac makes at Medium.
    func testThePhonesVerticalIsUnchanged() async throws {
        let url = StorageManager.clipURL(filename: "foldervertical-\(UUID().uuidString).mov")
        files.append(url)
        try await BandedVideo.make(at: url, size: Self.hd)
        let track = AimTrack(points: [AimPoint(time: 100.2, x: 0.3), AimPoint(time: 101.5, x: 0.7)])
        let timeline = AimTimeline(clipStart: 100)
        let phone = ClipExportSession(clipID: UUID(), source: url, aimTrack: track, timeline: timeline)
        await phone.load()
        let plan = phone.plan(for: .vertical)
        phone.close()

        let zoom = FramingPreset.starting(videoSize: Self.hd).zoom(videoSize: Self.hd)
        let keys = track.points.map { AimPath.Key(time: timeline.fileTime($0.time), center: CGPoint(x: $0.x, y: $0.y ?? 0.5)) }
        let before = ExportPlan(source: url, format: .vertical, label: nil, quality: phone.quality,
                                framing: VerticalFraming(zoom: zoom, center: keys[0].center).clamped(videoSize: Self.hd),
                                aim: AimPath(keys: keys))
        XCTAssertEqual(plan.verticalFraming, before.verticalFraming)
        XCTAssertEqual(plan.aimPath, before.aimPath)

        // The Mac's Vertical of the same clip, at Medium, frames it the same way.
        let item = FolderExportSession.Item(clipID: UUID(), source: url, label: nil, folderName: "G", filename: "C",
                                            storedAim: track.fileKeys(on: timeline))
        let mac = FolderExportSession(items: [item], folder: ExportFolder(defaults: defaults))
            .plan(for: item, format: .vertical, framed: AutoFollowBatch.stored(item.storedAim!, videoSize: Self.hd))
        XCTAssertEqual(FramingPreset.starting(videoSize: Self.hd), .medium)
        XCTAssertEqual(mac.verticalFraming, plan.verticalFraming)
        XCTAssertEqual(mac.aimPath, plan.aimPath)
    }

    /// A 9:16 reel's clip framed by the shared helper as the reel's own code did before.
    func testA9By16ReelAtMediumIsUnchanged() async throws {
        let filename = "foldervertical-\(UUID().uuidString).mov"
        let url = StorageManager.clipURL(filename: filename)
        files.append(url)
        try await BandedVideo.make(at: url, size: Self.hd)
        let id = UUID()
        clipIDs.append(id)
        let item = ReelItem(clipID: id, gameID: UUID(), gameTitle: "G", gameDate: .now, startSeconds: 0, clipFilename: filename, duration: 2)
        let reel = ReelSession(kind: .game, items: [item], scan: { _, _ in Self.movingSamples })
        reel.format = .tall
        reel.zoom = .medium
        let plan = try await reel.plan(for: [item])
        let segment = try XCTUnwrap(plan.segments.first)

        let zoom = FramingPreset.medium.zoom(videoSize: Self.hd)
        let path = AimPath(keys: AutoAim.keys(from: Self.movingSamples, zoom: zoom, videoSize: Self.hd))
        XCTAssertFalse(path.isStatic)
        XCTAssertEqual(segment.framing, VerticalFraming(zoom: zoom).clamped(videoSize: Self.hd))
        XCTAssertEqual(segment.aimPath, path)
        XCTAssertEqual(StorageManager.loadMotionScan(forClipID: id, source: url), Self.movingSamples)
    }
}
