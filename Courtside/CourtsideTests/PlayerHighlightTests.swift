import AVFoundation
import CoreImage
import SwiftData
import XCTest
@testable import Courtside

@MainActor final class PlayerHighlightTests: XCTestCase {
    private var files: [URL] = []
    private let highlight = PlayerHighlight(time: 1, x: 0.5, y: 0.5)
    override func tearDown() async throws { files.forEach { try? FileManager.default.removeItem(at: $0) } }
    private func temp(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "freeze-\(UUID())-\(name).mov")
        files.append(url); return url
    }
    private func source(rotated: Bool = false, tone: Bool = true, size: CGSize = CGSize(width: 320, height: 180)) async throws -> URL {
        let url = temp("source")
        try await TestMedia.makeVideo(at: url, seconds: 3, fps: 30,
                                      transform: rotated ? CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 180, ty: 0) : .identity,
                                      size: size, withTone: tone)
        return url
    }
    private func pixel(_ url: URL, time: Double, x: Double = 0.2, y: Double = 0.2) async throws -> [Float] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero; generator.requestedTimeToleranceAfter = .zero
        let result = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 60000))
        let image = CIImage(cgImage: result.image)
        let region = CGRect(x: x * image.extent.width - 1, y: (1-y) * image.extent.height - 1, width: 3, height: 3)
        let average = image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: region)])
        var rgba = [Float](repeating: 0, count: 4)
        CIContext().render(average, toBitmap: &rgba, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: CGColorSpaceCreateDeviceRGB())
        return rgba
    }
    private func duration(_ url: URL) async throws -> Double { try await AVURLAsset(url: url).load(.duration).seconds }

    func testFreezeAddsOneSecondHoldsExactFrameAndResumesAudio() async throws {
        let input = try await source(), output = temp("held")
        let bytes = try Data(contentsOf: input)
        try await ClipExtractor.exportForSharing(ExportPlan(source: input, format: .original, label: nil, playerHighlight: highlight), to: output) { _ in }
        let length = try await duration(output)
        XCTAssertEqual(length, 4, accuracy: 0.05)
        let a = try await pixel(output, time: 1.2), b = try await pixel(output, time: 1.8)
        let chosen = try await pixel(input, time: 1)
        XCTAssertEqual(a[0], b[0], accuracy: 0.02)
        XCTAssertEqual(a[0], chosen[0], accuracy: 0.03)
        let after = try await pixel(output, time: 2.4), originalAfter = try await pixel(input, time: 1.4)
        XCTAssertEqual(after[0], originalAfter[0], accuracy: 0.03)
        let beforeAudio = try await TestMedia.audioLevel(of: output, from: 0.2, to: 0.8)
        let heldAudio = try await TestMedia.audioLevel(of: output, from: 1.2, to: 1.8)
        let afterAudio = try await TestMedia.audioLevel(of: output, from: 2.2, to: 2.8)
        XCTAssertGreaterThan(beforeAudio, 0.01); XCTAssertLessThan(heldAudio, 0.001); XCTAssertGreaterThan(afterAudio, 0.01)
        XCTAssertEqual(try Data(contentsOf: input), bytes)
    }

    func testRingAppearsOnlyDuringHoldAtChosenSourcePosition() async throws {
        let input = try await source(), output = temp("ring")
        let choice = PlayerHighlight(time: 1, x: 0.35, y: 0.3)
        try await ClipExtractor.exportForSharing(ExportPlan(source: input, format: .original, label: nil, playerHighlight: choice), to: output) { _ in }
        let x = choice.x + choice.radius * 180 / 320
        let ring = try await pixel(output, time: 1.5, x: x, y: choice.y)
        let before = try await pixel(output, time: 0.5, x: x, y: choice.y)
        let after = try await pixel(output, time: 2.5, x: x, y: choice.y)
        XCTAssertGreaterThan(ring[1] - ring[0], 0.2)
        XCTAssertLessThan(abs(before[1] - before[0]), 0.05)
        XCTAssertLessThan(abs(after[1] - after[0]), 0.05)
    }

    func testRotatedPortraitAndVerticalExportKeepRingAndEndCardTiming() async throws {
        let input = try await source(rotated: true), output = temp("portrait")
        let plan = ExportPlan(source: input, format: .vertical, label: nil, endCard: .snagPlay, playerHighlight: highlight)
        try await ClipExtractor.exportForSharing(plan, to: output) { _ in }
        let size = try await SlowMoComposer.displaySize(of: output)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        let length = try await duration(output)
        XCTAssertEqual(length, 5.5, accuracy: 0.06)
        let ring = try await pixel(output, time: 1.5, x: 0.5 + 0.12 * 320 / 180, y: 0.5)
        XCTAssertGreaterThan(ring[1] - ring[0], 0.2)
        let reel = temp("portrait-reel")
        try await ClipExtractor.exportReel(ReelPlan(segments: [.init(source: input, playerHighlight: highlight)],
                                                   format: .tall, opening: nil, endCard: nil, watermark: false,
                                                   sound: .clipAudio, maxLongSide: 1920), to: reel) { _ in }
        let reelRing = try await pixel(reel, time: 1.5, x: 0.5 + 0.12 * 320 / 180, y: 0.5)
        XCTAssertGreaterThan(reelRing[1] - reelRing[0], 0.2)
    }

    func testSlowMotionMapsStoredMomentBeforeAddingOneSecond() async throws {
        let input = try await source(), slow = temp("slow"), output = temp("slow-held")
        try await ClipExtractor.exportSlowMo(clipURL: input, segment: .init(start: 0.5, end: 2), speed: .half, to: slow) { _ in }
        let timeline = AimTimeline(clipStart: 10, slowMo: (.half, .init(start: 0.5, end: 2)))
        let stored = PlayerHighlight(time: 11, x: 0.5, y: 0.5)
        let mapped = try XCTUnwrap(stored.onFile(window: .init(start: 10, end: 13), timeline: timeline))
        XCTAssertEqual(mapped.time, 1.5)
        try await ClipExtractor.exportForSharing(ExportPlan(source: slow, format: .original, label: nil, playerHighlight: mapped), to: output) { _ in }
        let length = try await duration(output)
        XCTAssertEqual(length, 5.5, accuracy: 0.1)
        let a = try await pixel(output, time: 1.7), b = try await pixel(output, time: 2.3)
        XCTAssertEqual(a[0], b[0], accuracy: 0.02)
    }

    func testReelMusicContinuesWhileClipAudioPausesAndCardsShift() async throws {
        let input = try await source(), output = temp("reel-music"), silent = temp("reel-audio")
        var plan = ReelPlan(segments: [.init(source: input, playerHighlight: highlight), .init(source: input)],
                            format: .wide, opening: .snagPlay, endCard: .snagPlay, watermark: false,
                            sound: .music(input), maxLongSide: 1280)
        try await ClipExtractor.exportReel(plan, to: output) { _ in }
        let length = try await duration(output)
        XCTAssertEqual(length, 10, accuracy: 0.1)
        let music = try await TestMedia.audioLevel(of: output, from: 2.55, to: 2.75)
        XCTAssertGreaterThan(music, 0.001)
        plan.sound = .clipAudio
        try await ClipExtractor.exportReel(plan, to: silent) { _ in }
        let gap = try await TestMedia.audioLevel(of: silent, from: 2.7, to: 3.2)
        XCTAssertLessThan(gap, 0.001)
        let second = try await TestMedia.audioLevel(of: silent, from: 5.7, to: 6.2)
        XCTAssertGreaterThan(second, 0.01)
    }

    func testVerticalAimStopsDuringHoldThenResumesOnSourceTime() async throws {
        let size = CGSize(width: 1280, height: 720)
        let input = try await source(size: size), output = temp("moving-aim")
        let framing = VerticalFraming(zoom: 0.5)
        let path = AimPath(keys: [.init(time: 0, center: CGPoint(x: 0.3, y: 0.5)),
                                  .init(time: 3, center: CGPoint(x: 0.7, y: 0.5))])
        try await ClipExtractor.exportForSharing(ExportPlan(source: input, format: .vertical, label: nil,
                                                           framing: framing, aim: path, playerHighlight: highlight), to: output) { _ in }
        let placed = path.motion(zoom: framing.zoom, videoSize: size).framing(at: 1).foreground(videoSize: size)
        let x = (placed.minX + (highlight.x + highlight.radius * size.height / size.width) * placed.width) / 1080
        let y = 1 - (placed.minY + 0.5 * placed.height) / 1920
        let a = try await pixel(output, time: 1.2, x: x, y: y)
        let b = try await pixel(output, time: 1.8, x: x, y: y)
        XCTAssertGreaterThan(a[1] - a[0], 0.15)
        XCTAssertGreaterThan(b[1] - b[0], 0.15)
        XCTAssertEqual(a[1], b[1], accuracy: 0.03)
    }

    func testCancelledHighlightedExportLeavesNoRenderedFile() async throws {
        let input = try await source(), output = temp("cancelled")
        let task = Task {
            try await ClipExtractor.exportForSharing(ExportPlan(source: input, format: .original, label: nil, playerHighlight: highlight), to: output) { _ in }
        }
        task.cancel()
        do { try await task.value; XCTFail("Expected cancellation") }
        catch is CancellationError { }
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: input.path))
    }

    func testTrimOmissionAndInvalidMetadataNeverHighlightAnotherMoment() {
        XCTAssertNil(PlayerHighlight(time: 9, x: 0.5, y: 0.5).onFile(window: .init(start: 10, end: 13), timeline: .init(clipStart: 10)))
        XCTAssertNil(PlayerHighlight(time: 13, x: 0.5, y: 0.5).onFile(window: .init(start: 10, end: 13), timeline: .init(clipStart: 10)))
        XCTAssertFalse(PlayerHighlight(time: .nan, x: 0.5, y: 0.5).isValid)
        XCTAssertFalse(PlayerHighlight(time: 1, x: 2, y: 0.5).isValid)
        XCTAssertFalse(PlayerHighlight(time: 1, x: 0.5, y: 0.5, radius: -1).isValid)
    }

    func testBoundaryFreezeAtStartAndNearEndAndNoAudio() async throws {
        let input = try await source(tone: false)
        let short = temp("short-source")
        try await ClipExtractor.export(source: input, window: .init(start: 0, end: 0.3), to: short) { _ in }
        for source in [input, short] {
            let video = try await AVURLAsset(url: source).loadTracks(withMediaType: .video)[0]
            let range = try await video.load(.timeRange)
            // Exercise actual boundary frames, including clips shorter than the hold.
            for time in [range.start.seconds, range.end.seconds - 0.001] {
                let output = temp("edge")
                try await ClipExtractor.exportForSharing(ExportPlan(source: source, format: .original, label: nil,
                                                                   playerHighlight: .init(time: time, x: 0.1, y: 0.9)), to: output) { _ in }
                let length = try await duration(output)
                XCTAssertEqual(length, range.duration.seconds + 1, accuracy: 0.07, "boundary \(time), source range \(range)")
            }
        }
    }

    func testSessionCancelSaveRemoveAndExportPaths() async throws {
        let input = try await source()
        let container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, Player.self, Organizer.self, SuggestedMoment.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clip = Clip(filename: input.lastPathComponent, startSeconds: 10, endSeconds: 13, fileSize: 1, markSeconds: 11)
        container.mainContext.insert(clip)
        let session = PlayerHighlightSession(clip: clip, source: input)
        await session.load()
        session.place(at: CGPoint(x: 25, y: 40), size: CGSize(width: 100, height: 100))
        XCTAssertNil(clip.playerHighlight)
        XCTAssertTrue(session.save(in: container.mainContext))
        XCTAssertEqual(clip.playerHighlight?.x, 0.25)
        XCTAssertEqual(clip.playerHighlight?.time ?? 0, 11, accuracy: 0.04)
        let phone = ClipExportSession(clip: clip, source: input, context: container.mainContext)
        let folder = FolderExportSession.item(for: clip, source: input)
        XCTAssertNotNil(phone.plan(for: .original).playerHighlight)
        XCTAssertFalse(phone.plan(for: .original).isUnchangedSource)
        XCTAssertEqual(folder.playerHighlight, phone.playerHighlight)
        let reel = ReelItem(clip: clip)
        XCTAssertEqual(reel.length, 4)
        session.close()
        XCTAssertNotNil(clip.playerHighlight)
        XCTAssertTrue(session.save(in: container.mainContext, removing: true))
        XCTAssertNil(clip.playerHighlight)
        phone.close()
    }

    func testDraftSnapshotAndOldDraftCompatibility() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "freeze-draft-\(UUID())")
        files.append(directory)
        StorageManager.prepareDirectories()
        let name = "freeze-test-\(UUID()).mov"
        let clipFile = StorageManager.clipURL(filename: name)
        files.append(clipFile); try Data("test fixture".utf8).write(to: clipFile)
        var item = ReelItem(clipID: UUID(), gameID: UUID(), gameTitle: "Game", gameDate: .now, startSeconds: 10,
                            clipFilename: name, duration: 3, playerHighlight: .init(time: 11, x: 0.4, y: 0.6))
        let session = ReelSession(kind: .game, items: [item])
        XCTAssertTrue(session.saveDraft(in: directory))
        let saved = try XCTUnwrap(StorageManager.loadReelDrafts(in: directory).first)
        item.playerHighlight = nil
        let resumed = ReelSession(kind: .game, items: [])
        resumed.restoreDraft(saved, available: [item], in: directory)
        XCTAssertEqual(resumed.items.first?.playerHighlight?.x, 0.4)
        let old = try JSONDecoder().decode(ReelDraft.Entry.self, from: Data("{\"clipID\":\"\(item.clipID)\",\"usesSlowMo\":false}".utf8))
        XCTAssertNil(old.highlightWasSaved)
        session.close(); resumed.close()
    }

    func testCacheChangesWithHighlightAndRemoval() throws {
        let source = temp("stamp")
        let id = UUID()
        let plain = LabelledExportCache.Key(clipID: id, source: .init(source), format: .original, label: nil, quality: .full)
        let marked = LabelledExportCache.Key(clipID: id, source: .init(source), format: .original, label: nil, quality: .full, playerHighlight: highlight)
        XCTAssertNotEqual(plain, marked)
        XCTAssertEqual(plain.slot, marked.slot)
    }
}
