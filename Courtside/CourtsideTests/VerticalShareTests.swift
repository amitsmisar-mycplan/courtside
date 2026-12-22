import AVFoundation
import XCTest
import SwiftData
@testable import Courtside

private final class UnavailableSharePhotos: PhotoLibrarySaving, @unchecked Sendable {
    var requests = 0
    var saves = 0
    func requestAddAccess() async -> PhotoAccess { requests += 1; return .denied }
    func saveVideo(at url: URL) async throws { saves += 1 }
}

@MainActor private final class InspectingVerticalSharer: FileSharing {
    var urls: [URL] = []
    var sizes: [CGSize] = []
    var durations: [Double] = []
    var audioCounts: [Int] = []
    var hold = false
    var pending: CheckedContinuation<Void, Never>?
    func share(_ url: URL) async {
        urls.append(url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let asset = AVURLAsset(url: url)
        sizes.append((try? await SlowMoComposer.displaySize(of: url)) ?? .zero)
        durations.append((try? await asset.load(.duration).seconds) ?? 0)
        audioCounts.append((try? await asset.loadTracks(withMediaType: .audio).count) ?? 0)
        if hold { await withCheckedContinuation { pending = $0 } }
    }
    func release() { pending?.resume(); pending = nil }
}

@MainActor final class VerticalShareTests: XCTestCase {
    private var source: URL!
    override func setUp() async throws {
        StorageManager.prepareDirectories()
        LabelledExportCache.shared.removeAll()
        source = FileManager.default.temporaryDirectory.appendingPathComponent("vertical-share-\(UUID()).mov")
        try await TestMedia.makeVideo(at: source, seconds: 2, fps: 30,
                                      size: CGSize(width: 1280, height: 720), gray: 128, withTone: true)
    }
    override func tearDown() async throws {
        LabelledExportCache.shared.removeAll()
        try? FileManager.default.removeItem(at: source)
    }
    private func exports(_ id: UUID) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: StorageManager.exportsDirectory.path)) ?? [])
            .filter { $0.hasPrefix(id.uuidString) }
    }
    private func wait(until ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(90)
        while !ready(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(ready(), "Operation did not reach the expected state")
    }
    func testOriginalSharesSourceWithoutPhotosPermissionAndRejectsRapidSecondTap() async {
        let photos = UnavailableSharePhotos(), sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: source, photos: photos, destination: .share, sharer: sharer)
        session.export(.original)
        session.export(.vertical)
        await session.finish()
        XCTAssertEqual(session.phase, .shareClosed)
        XCTAssertEqual(sharer.urls, [source])
        XCTAssertEqual(photos.requests, 0)
        XCTAssertEqual(photos.saves, 0)
        XCTAssertTrue(exports(session.clipID).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }
    func testVerticalLivesUntilShareDismissalThenIsRemoved() async throws {
        let before = try Data(contentsOf: source)
        let photos = UnavailableSharePhotos(), sharer = InspectingVerticalSharer()
        sharer.hold = true
        let session = ClipExportSession(clipID: UUID(), source: source, photos: photos, destination: .share, sharer: sharer)
        session.export(.vertical)
        try await wait { sharer.pending != nil }
        defer { sharer.release() }
        let url = try XCTUnwrap(sharer.urls.first)
        XCTAssertEqual(session.phase, .sharing)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        // SwiftUI disappearance/cancellation must not remove an activity's live file.
        session.close()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        sharer.release()
        await session.finish()
        XCTAssertEqual(session.phase, .shareClosed)
        XCTAssertEqual(sharer.sizes, [CGSize(width: 1080, height: 1920)])
        XCTAssertEqual(sharer.durations[0], 2, accuracy: 0.1)
        XCTAssertEqual(sharer.audioCounts, [1])
        XCTAssertEqual(photos.requests, 0)
        XCTAssertEqual(photos.saves, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(exports(session.clipID).isEmpty)
        XCTAssertEqual(try Data(contentsOf: source), before)
    }
    func testLandscapeUsesExistingFramingAndStoredAimPoints() async throws {
        let track = AimTrack(points: [.init(time: 10, x: 0.3), .init(time: 11, x: 0.7)])
        let session = ClipExportSession(clipID: UUID(), source: source, aimTrack: track,
                                        timeline: AimTimeline(clipStart: 10, slowMo: nil), destination: .share)
        await session.load()
        defer { session.close() }
        session.choose(.vertical)
        XCTAssertTrue(session.isLoaded)
        XCTAssertEqual(session.phase, .framing)
        XCTAssertEqual(session.aimKeys.map(\.time), [0, 1])
        XCTAssertEqual(session.aimKeys.map { $0.center.x }, [0.3, 0.7])
        XCTAssertNotNil(session.plan(for: .vertical).aimPath)
        XCTAssertLessThanOrEqual(session.zoom, session.maxZoom)
        session.cancelFraming()
        XCTAssertEqual(session.phase, .choosing)
        XCTAssertTrue(exports(session.clipID).isEmpty)
    }
    func testPortraitSharesWithoutLandscapeFraming() async throws {
        let portrait = source.deletingLastPathComponent().appendingPathComponent("portrait-\(UUID()).mov")
        defer { try? FileManager.default.removeItem(at: portrait) }
        try await TestMedia.makeVideo(at: portrait, seconds: 1, fps: 30, size: CGSize(width: 360, height: 640), withTone: true)
        let sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: portrait, destination: .share, sharer: sharer)
        await session.load()
        defer { session.close() }
        XCTAssertFalse(session.canFrame)
        session.choose(.vertical)
        await session.finish()
        XCTAssertEqual(session.phase, .shareClosed)
        XCTAssertEqual(sharer.sizes, [CGSize(width: 1080, height: 1920)])
        XCTAssertTrue(exports(session.clipID).isEmpty)
    }
    func testVerticalCarriesLabelsPlayerBannerBrandingAndEndCard() async throws {
        let sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: source,
            label: .init(team: "Eagles", opponent: "Lakers", tournament: "Cup", date: .now),
            playerLowerThird: .init(name: "Sam", number: "7", colorName: "blue"), watermark: true,
            endCardOptions: [.snagPlay], endCardChoice: .snagPlay, destination: .share, sharer: sharer)
        XCTAssertEqual(session.plan(for: .vertical).frameSteps.count, 3)
        XCTAssertEqual(session.plan(for: .vertical).endCard, .snagPlay)
        session.export(.vertical)
        await session.finish()
        XCTAssertEqual(session.phase, .shareClosed)
        XCTAssertEqual(sharer.durations.first ?? 0, 3.5, accuracy: 0.1)
        XCTAssertTrue(exports(session.clipID).isEmpty, "even branded vertical shares are transient")
    }
    func testMissingSourceFailsWithoutSharingOrLeavingFiles() async {
        let sharer = InspectingVerticalSharer()
        let missing = source.deletingLastPathComponent().appendingPathComponent("absent-\(UUID()).mov")
        let session = ClipExportSession(clipID: UUID(), source: missing, destination: .share, sharer: sharer)
        session.export(.vertical)
        await session.finish()
        guard case .failed = session.phase else { return XCTFail("Expected export failure") }
        XCTAssertTrue(sharer.urls.isEmpty)
        XCTAssertTrue(exports(session.clipID).isEmpty)
    }
    func testImmediateCancellationNeverShares() async {
        let sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: source, destination: .share, sharer: sharer)
        session.export(.vertical)
        session.cancel()
        await session.finish()
        XCTAssertEqual(session.phase, .choosing)
        XCTAssertTrue(sharer.urls.isEmpty)
        XCTAssertTrue(exports(session.clipID).isEmpty)
    }
    func testCancellationDuringRenderCleansPartialFile() async throws {
        let sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: source, destination: .share, sharer: sharer)
        session.export(.vertical)
        try await wait { session.renderStartedAt != nil || !session.isBusy }
        session.cancel()
        await session.finish()
        XCTAssertEqual(session.phase, .choosing)
        XCTAssertTrue(sharer.urls.isEmpty)
        XCTAssertTrue(exports(session.clipID).isEmpty)
    }
    func testRepeatedVerticalSharingRecreatesOnlyTemporaryOutput() async {
        let sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: source, destination: .share, sharer: sharer)
        for _ in 0..<2 {
            session.export(.vertical)
            await session.finish()
            XCTAssertEqual(session.phase, .shareClosed)
            XCTAssertTrue(exports(session.clipID).isEmpty)
        }
        XCTAssertEqual(sharer.urls.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }
    func testSharingFramingDoesNotChangeStoredClipAim() async throws {
        let container = try ModelContainer(for: Game.self, Mark.self, Clip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clip = Clip(filename: "fixture.mov", startSeconds: 10, endSeconds: 12, fileSize: 1)
        clip.aimTrack = AimTrack(points: [.init(time: 10, x: 0.3), .init(time: 11, x: 0.7)])
        container.mainContext.insert(clip)
        try container.mainContext.save()
        let before = clip.aimTrackData
        let session = ClipExportSession(clip: clip, source: source, context: container.mainContext, destination: .share)
        await session.load()
        defer { session.close() }
        session.choose(.vertical)
        session.setAutoFollow(false)
        XCTAssertEqual(session.aimKeys.first?.center.x, 0.5)
        XCTAssertEqual(clip.aimTrackData, before)
        XCTAssertFalse(container.mainContext.hasChanges)
    }

    func testSelectedSlowMoIsSharedWithoutSlowingItAgain() async throws {
        let slow = source.deletingLastPathComponent().appendingPathComponent("slow-share-\(UUID()).mov")
        defer { try? FileManager.default.removeItem(at: slow) }
        let segment = SlowMoSegment(start: 0.5, end: 1.5)
        try await ClipExtractor.exportSlowMo(clipURL: source, segment: segment, speed: .half, to: slow, progress: { _ in })
        let sharer = InspectingVerticalSharer()
        let session = ClipExportSession(clipID: UUID(), source: slow,
            aimTrack: AimTrack(points: [.init(time: 10, x: 0.3), .init(time: 11.5, x: 0.7)]),
            timeline: AimTimeline(clipStart: 10, slowMo: (.half, segment)), destination: .share, sharer: sharer)
        await session.load()
        defer { session.close() }
        XCTAssertEqual(session.aimKeys.map(\.time), [0, 2.5])
        session.export(.vertical)
        await session.finish()
        XCTAssertEqual(session.phase, .shareClosed)
        XCTAssertEqual(sharer.durations.first ?? 0, 3, accuracy: 0.1)
        XCTAssertEqual(sharer.audioCounts, [1])
        XCTAssertTrue(FileManager.default.fileExists(atPath: slow.path))
        XCTAssertTrue(exports(session.clipID).isEmpty)
    }

    func testOriginalReusesExistingShareCacheWithoutRemovingIt() async {
        let id = UUID(), sharer = InspectingVerticalSharer()
        let old = ClipShareSession(clipID: id, source: source, label: nil, watermark: true, sharer: sharer)
        old.start()
        await old.finish()
        let session = ClipExportSession(clipID: id, source: source, watermark: true, destination: .share, sharer: sharer)
        session.export(.original)
        await session.finish()
        XCTAssertEqual(session.phase, .shareClosed)
        XCTAssertEqual(sharer.urls.count, 2)
        XCTAssertEqual(sharer.urls.first, sharer.urls.last)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sharer.urls[0].path))
        XCTAssertNil(session.renderStartedAt, "reuse the existing cached Original")
    }
}
