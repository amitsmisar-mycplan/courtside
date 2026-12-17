import AVFoundation
import CoreImage
import SwiftData
import XCTest
import UIKit
@testable import Courtside

final class PlayerLowerThirdTests: XCTestCase {
    private let tag = PlayerLowerThird(name: "Sam", number: "00", colorName: "blue")
    private var files: [URL] = []

    override func tearDown() {
        files.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    private func temp(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lower-third-\(name)-\(UUID()).mov")
        files.append(url)
        return url
    }

    func testSettingDefaultsOffAndCanBeEnabled() {
        let name = "lower-third-\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertFalse(PlayerLowerThirdSettings.isEnabled(defaults: defaults))
        defaults.set(true, forKey: PlayerLowerThirdSettings.key)
        XCTAssertTrue(PlayerLowerThirdSettings.isEnabled(defaults: defaults))
    }

    @MainActor func testTagSnapshotOmitsOffUntaggedAndBlankNames() {
        let player = Player(name: " Sam ", number: "00", color: .red)
        XCTAssertNil(PlayerLowerThird.forExport(player: player, enabled: false))
        XCTAssertNil(PlayerLowerThird.forExport(player: nil, enabled: true))
        let snapshot = PlayerLowerThird.forExport(player: player, enabled: true)
        XCTAssertEqual(snapshot?.title, "#00  Sam")
        player.name = "Changed"
        XCTAssertEqual(snapshot?.name, "Sam")
        player.name = " "
        XCTAssertNil(PlayerLowerThird.forExport(player: player, enabled: true))
    }

    func testTimingIsOpeningOnlyAndClampedForShortClips() {
        XCTAssertEqual(PlayerLowerThirdTiming.windows(duration: 12), [.init(start: 0, end: 3)])
        XCTAssertEqual(PlayerLowerThirdTiming.windows(duration: 0.4), [.init(start: 0, end: 0.4)])
        for duration in [0.0, -1, .infinity, .nan] {
            XCTAssertTrue(PlayerLowerThirdTiming.windows(duration: duration).isEmpty)
        }
        let windows = PlayerLowerThirdTiming.windows(duration: 0.4)
        let fade = PlayerLowerThirdTiming.fade(duration: 0.4)
        XCTAssertEqual(LabelTiming.opacity(at: 0.2, windows: windows, fade: fade), 1)
        XCTAssertEqual(LabelTiming.opacity(at: 0.4, windows: windows, fade: fade), 0)
    }

    func testPlacementClearsLabelsBrandingAndSafeAreas() throws {
        for canvas in [CGSize(width: 1920, height: 1080), CGSize(width: 1080, height: 1920),
                       CGSize(width: 720, height: 1280), CGSize(width: 640, height: 480)] {
            let banner = PlayerLowerThirdPlacement(canvas: canvas).frame
            let label = LabelPlacement(canvas: canvas)
            XCTAssertGreaterThan(banner.minY, label.origin.y + WatermarkPlacement.labelBoxMaxHeight(label))
            XCTAssertLessThanOrEqual(banner.maxX, canvas.width * 0.76 + 1)
            XCTAssertLessThan(banner.maxY, canvas.height)
            let mark = try XCTUnwrap(WatermarkStep.image(canvas: canvas))
            XCTAssertFalse(banner.intersects(mark.extent))
            if canvas.height > canvas.width { XCTAssertGreaterThan(banner.minY, canvas.height * 0.22) }
        }
    }

    func testLongUnicodeNamesRenderWithinTheBanner() throws {
        let canvas = CGSize(width: 1080, height: 1920)
        let long = PlayerLowerThird(name: String(repeating: "Zoë 🏀 李 ", count: 30), number: "123", colorName: "yellow")
        let image = try XCTUnwrap(PlayerLowerThirdStep.image(player: long, canvas: canvas))
        let frame = PlayerLowerThirdPlacement(canvas: canvas).frame
        XCTAssertLessThanOrEqual(image.extent.width, ceil(frame.width) + 0.001)
        XCTAssertLessThanOrEqual(image.extent.maxX, canvas.width * 0.76 + 1)
        XCTAssertNotNil(CIContext().createCGImage(image, from: image.extent))
        let background = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(origin: .zero, size: canvas))
        let preview = try XCTUnwrap(CIContext().createCGImage(image.composited(over: background), from: background.extent))
        let attachment = XCTAttachment(image: UIImage(cgImage: preview))
        attachment.name = "Long player name — vertical"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(PlayerLowerThird(name: "Sam", number: nil, colorName: "blue").title, "Sam")
    }

    func testBannerAloneRequiresRenderAndUsesExportQuality() {
        let source = temp("source")
        let plain = ExportPlan(source: source, format: .original, label: nil)
        XCTAssertTrue(plain.isUnchangedSource)
        let banner = ExportPlan(source: source, format: .original, label: nil, quality: .hd1080, playerLowerThird: tag)
        XCTAssertFalse(banner.isUnchangedSource)
        XCTAssertEqual(banner.maxLongSide, 1920)
        XCTAssertEqual(banner.frameSteps.count, 1)
    }

    @MainActor func testCacheKeysChangeWithNameNumberColorOrRemoval() {
        let id = UUID(), stamp = LabelledExportCache.SourceStamp(temp("source"))
        func key(_ tag: PlayerLowerThird?) -> LabelledExportCache.Key {
            .init(clipID: id, source: stamp, format: .original, label: nil, quality: .hd1080, playerLowerThird: tag)
        }
        for other in [nil, PlayerLowerThird(name: "Alex", number: "00", colorName: "blue"),
                      PlayerLowerThird(name: "Sam", number: "7", colorName: "blue"),
                      PlayerLowerThird(name: "Sam", number: "00", colorName: "red")] {
            XCTAssertNotEqual(key(tag), key(other))
            XCTAssertEqual(key(tag).slot, key(other).slot)
        }
    }

    @MainActor func testSaveShareAndFolderPlansCarryTheBanner() {
        let source = temp("source"), id = UUID()
        let save = ClipExportSession(clipID: id, source: source, playerLowerThird: tag)
        let share = ClipShareSession(clipID: id, source: source, label: nil, playerLowerThird: tag)
        XCTAssertEqual(save.plan(for: .original).frameSteps.count, 1)
        XCTAssertEqual(save.plan(for: .vertical).frameSteps.count, 1)
        XCTAssertEqual(share.plan.frameSteps.count, 1)
        XCTAssertTrue(share.additions.contains("player banner"))
        let item = FolderExportSession.Item(clipID: id, source: source, label: nil,
                                            folderName: "Test", filename: "Test", playerLowerThird: tag)
        let session = FolderExportSession(items: [item])
        XCTAssertEqual(session.plan(for: item).frameSteps.count, 1)
        XCTAssertEqual(session.cacheKey(for: item, plan: session.plan(for: item)).playerLowerThird, tag)
    }

    private func brightness(_ url: URL, at time: Double, canvas: CGSize) async throws -> Double {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let cg = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
        if time == 1 {
            let attachment = XCTAttachment(image: UIImage(cgImage: cg))
            attachment.name = "Player banner — " + url.lastPathComponent
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let layout = PlayerLowerThirdPlacement(canvas: canvas)
        // Bottom padding, safely inside the dark banner, away from accent and text.
        let rect = CGRect(x: layout.frame.minX + layout.padding * 2, y: layout.frame.minY + 2,
                          width: layout.padding, height: max(2, layout.padding / 3))
        let average = CIImage(cgImage: cg).applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: rect)])
        var bytes = [UInt8](repeating: 0, count: 4)
        CIContext().render(average, toBitmap: &bytes, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        return Double(bytes[0]) / 255
    }

    private func source() async throws -> URL {
        let url = temp("source")
        try await TestMedia.makeVideo(at: url, seconds: 5, fps: 30, size: CGSize(width: 1280, height: 720), gray: 128, withTone: true)
        return url
    }

    func testRealOriginalExportShowsOpeningBannerAndPreservesAudioDuration() async throws {
        let input = try await source(), output = temp("original")
        try await ClipExtractor.exportForSharing(ExportPlan(source: input, format: .original, label: nil, playerLowerThird: tag), to: output) { _ in }
        let canvas = CGSize(width: 1280, height: 720)
        let opening = try await brightness(output, at: 1, canvas: canvas)
        let later = try await brightness(output, at: 4, canvas: canvas)
        XCTAssertLessThan(opening, later - 0.15)
        let duration = try await AVURLAsset(url: output).load(.duration).seconds
        let audio = try await AVURLAsset(url: output).loadTracks(withMediaType: .audio)
        XCTAssertEqual(duration, 5, accuracy: 0.1)
        XCTAssertEqual(audio.count, 1)
    }

    func testRealSlowMoExportUsesOutputSecondsForBanner() async throws {
        let input = try await source(), slow = temp("slow"), output = temp("slow-banner")
        try await ClipExtractor.exportSlowMo(clipURL: input, segment: .init(start: 1, end: 3), speed: .half, to: slow) { _ in }
        try await ClipExtractor.exportForSharing(ExportPlan(source: slow, format: .original, label: nil, playerLowerThird: tag), to: output) { _ in }
        let canvas = CGSize(width: 1280, height: 720)
        let opening = try await brightness(output, at: 1, canvas: canvas)
        let later = try await brightness(output, at: 4, canvas: canvas)
        XCTAssertLessThan(opening, later - 0.15)
        let duration = try await AVURLAsset(url: output).load(.duration).seconds
        XCTAssertEqual(duration, 7, accuracy: 0.1)
    }

    func testRealVerticalExportHasBannerWithLabelsAndEndCard() async throws {
        let input = try await source(), output = temp("vertical")
        let plan = ExportPlan(source: input, format: .vertical,
                              label: .init(team: "Eagles", opponent: "Lakers", tournament: "Cup", date: .now),
                              watermark: true, endCard: .snagPlay, playerLowerThird: tag)
        try await ClipExtractor.exportForSharing(plan, to: output) { _ in }
        let opening = try await brightness(output, at: 1, canvas: ExportFormat.verticalRenderSize)
        let later = try await brightness(output, at: 4, canvas: ExportFormat.verticalRenderSize)
        XCTAssertLessThan(opening, later - 0.10)
        let duration = try await AVURLAsset(url: output).load(.duration).seconds
        XCTAssertEqual(duration, 6.5, accuracy: 0.1)
    }

    func testRealReelRestartsBannerAndOmitsItOnUntaggedSegment() async throws {
        let input = try await source(), output = temp("reel")
        let plan = ReelPlan(segments: [.init(source: input, playerLowerThird: tag),
                                       .init(source: input, playerLowerThird: tag), .init(source: input)],
                            format: .wide, opening: .snagPlay, endCard: .snagPlay,
                            watermark: false, sound: .clipAudio, maxLongSide: 1280)
        try await ClipExtractor.exportReel(plan, to: output) { _ in }
        let canvas = CGSize(width: 1280, height: 720)
        let first = try await brightness(output, at: 2.5, canvas: canvas)
        let second = try await brightness(output, at: 7.5, canvas: canvas)
        let untagged = try await brightness(output, at: 12.5, canvas: canvas)
        XCTAssertLessThan(first, untagged - 0.15)
        XCTAssertLessThan(second, untagged - 0.15)
    }
}
