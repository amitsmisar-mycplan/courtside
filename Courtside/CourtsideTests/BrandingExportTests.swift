import AVFoundation
import CoreGraphics
import UIKit
import XCTest
@testable import Courtside

/// The SnagPlay mark and the end card in the export path (decision 0037): where the mark goes, real
/// exports sampled where it's drawn, the card's length and look, and that None changes nothing.
@MainActor
final class BrandingExportTests: XCTestCase {
    private var files: [URL] = []
    private var logos: [String] = []

    override func setUp() async throws {
        StorageManager.prepareDirectories()
    }

    override func tearDown() async throws {
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        logos.forEach(StorageManager.removeOrganizerLogo(filename:))
        LabelledExportCache.shared.removeAll()
    }

    private func tempURL(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString).mov")
        files.append(url)
        return url
    }

    /// Mid-gray at 30 fps with a tone, so the white mark and the card stand out.
    private func makeSource(seconds: Int, size: CGSize = CGSize(width: 1280, height: 720)) async throws -> URL {
        let url = tempURL("source")
        try await TestMedia.makeVideo(at: url, seconds: seconds, fps: 30, size: size, gray: 128, withTone: true)
        return url
    }

    private func export(_ plan: ExportPlan) async throws -> URL {
        let output = tempURL("export")
        try await ClipExtractor.exportForSharing(plan, to: output) { _ in }
        return output
    }

    private func seconds(of url: URL, _ type: AVMediaType? = nil) async throws -> Double {
        let asset = AVURLAsset(url: url)
        guard let type else { return try await asset.load(.duration).seconds }
        let tracks = try await asset.loadTracks(withMediaType: type)
        let track = try XCTUnwrap(tracks.first)
        return try await track.load(.timeRange).duration.seconds
    }

    /// The frame at `seconds` as RGBA pixels, top-left origin, as Photos shows it.
    private func frame(of url: URL, at seconds: Double) async throws -> (pixels: [UInt8], width: Int, height: Int) {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (pixels, width, height)
    }

    /// Brightest pixel (0...1, mean of RGB) in `rect`, given bottom-left origin like the placement.
    private func brightest(_ url: URL, at seconds: Double, in rect: CGRect) async throws -> Double {
        let (pixels, width, height) = try await frame(of: url, at: seconds)
        var best = 0.0
        for row in Int(CGFloat(height) - rect.maxY)..<Int(CGFloat(height) - rect.minY) {
            for column in Int(rect.minX)..<Int(rect.maxX) {
                let offset = (row * width + column) * 4
                best = max(best, (Double(pixels[offset]) + Double(pixels[offset + 1]) + Double(pixels[offset + 2])) / (3 * 255))
            }
        }
        return best
    }

    /// Mean color (0...1) of `rect`, top-left origin.
    private func meanColor(_ url: URL, at seconds: Double, in rect: CGRect) async throws -> (r: Double, g: Double, b: Double) {
        let (pixels, width, _) = try await frame(of: url, at: seconds)
        var sum = (0.0, 0.0, 0.0), count = 0.0
        for row in Int(rect.minY)..<Int(rect.maxY) {
            for column in Int(rect.minX)..<Int(rect.maxX) {
                let offset = (row * width + column) * 4
                sum.0 += Double(pixels[offset]) / 255
                sum.1 += Double(pixels[offset + 1]) / 255
                sum.2 += Double(pixels[offset + 2]) / 255
                count += 1
            }
        }
        return (sum.0 / count, sum.1 / count, sum.2 / count)
    }

    /// Where the mark lands on `canvas`, from the image the step actually draws.
    private func markFrame(canvas: CGSize) throws -> CGRect {
        try XCTUnwrap(WatermarkStep.image(canvas: canvas)).extent
    }

    // MARK: Watermark position

    func testMarkSitsLowerRightInWideFramesClearOfTheLabel() throws {
        for canvas in [CGSize(width: 1920, height: 1080), CGSize(width: 1280, height: 720), CGSize(width: 3840, height: 2160)] {
            let mark = try markFrame(canvas: canvas)
            XCTAssertLessThanOrEqual(mark.maxX, canvas.width * 0.95 + 0.5, "inside the 5 % margin")
            XCTAssertGreaterThanOrEqual(mark.minY, canvas.height * 0.05 - 0.5)
            XCTAssertGreaterThan(mark.minX, canvas.width * 0.75, "right of where the label can reach (5 % + 70 %)")
            XCTAssertLessThan(mark.maxY, canvas.height * 0.2, "in the lower corner")
            XCTAssertLessThan(mark.width, canvas.width * 0.15, "small")
        }
    }

    func testMarkSitsInTheTallSafeAreaAboveTheLabel() throws {
        for canvas in [ExportFormat.verticalRenderSize, CGSize(width: 720, height: 1280)] {
            let mark = try markFrame(canvas: canvas)
            let label = LabelPlacement(canvas: canvas)
            // Instagram and TikTok: captions in the bottom ~20 %, buttons on the right (decision 0019).
            XCTAssertGreaterThanOrEqual(mark.minX, canvas.width * 0.06 - 0.5)
            XCTAssertLessThanOrEqual(mark.maxX, canvas.width * 0.76, "short of the buttons on the right")
            XCTAssertGreaterThanOrEqual(mark.minY, canvas.height * 0.22, "above the caption band")
            XCTAssertGreaterThanOrEqual(mark.minY, label.origin.y + WatermarkPlacement.labelBoxMaxHeight(label),
                                        "above the tallest label box, so they never overlap")
            XCTAssertLessThan(mark.maxY, canvas.height * 0.4, "still in the lower part")
        }
    }

    func testTallestLabelBoxFitsUnderTheMark() throws {
        let canvas = ExportFormat.verticalRenderSize
        let text = LabelStep.LabelText(team: "Eagles", opponent: "Lakers", tournament: "Fall Classic", date: .now)
        let label = try XCTUnwrap(LabelRenderer.image(for: text, canvas: canvas)).extent
        XCTAssertLessThanOrEqual(label.maxY, try markFrame(canvas: canvas).minY)
    }

    func testMarkIsDrawnInRealExportsInBothShapes() async throws {
        // 16:9 Original.
        let wide = try await makeSource(seconds: 2)
        let plain = try await export(ExportPlan(source: wide, format: .original))
        let marked = try await export(ExportPlan(source: wide, format: .original, label: nil, watermark: true))
        let wideCanvas = CGSize(width: 1280, height: 720)
        let wideMark = try markFrame(canvas: wideCanvas)
        let markedLevel = try await brightest(marked, at: 1, in: wideMark)
        let plainLevel = try await brightest(plain, at: 1, in: wideMark)
        XCTAssertGreaterThan(markedLevel, 0.7, "white text in the lower right")
        XCTAssertLessThan(plainLevel, 0.6)
        let opposite = CGRect(x: wideCanvas.width - wideMark.maxX, y: wideMark.minY, width: wideMark.width, height: wideMark.height)
        let oppositeLevel = try await brightest(marked, at: 1, in: opposite)
        XCTAssertLessThan(oppositeLevel, 0.6, "nothing in the lower left")

        // 9:16 Vertical.
        let tall = try await export(ExportPlan(source: wide, format: .vertical, label: nil, watermark: true))
        let tallMark = try markFrame(canvas: ExportFormat.verticalRenderSize)
        let tallLevel = try await brightest(tall, at: 1, in: tallMark)
        XCTAssertGreaterThan(tallLevel, 0.7)
        let captionBand = CGRect(x: tallMark.minX, y: 40, width: tallMark.width, height: tallMark.height)
        let captionLevel = try await brightest(tall, at: 1, in: captionBand)
        XCTAssertLessThan(captionLevel, 0.6, "nothing in the caption band")
    }

    // MARK: End card

    func testEndCardAddsOneAndAHalfSecondsAndIsSilent() async throws {
        let source = try await makeSource(seconds: 3)
        let before = try await seconds(of: source)
        let output = try await export(ExportPlan(source: source, format: .original, label: nil, endCard: .snagPlay))
        let after = try await seconds(of: output)
        XCTAssertEqual(after - before, EndCard.duration, accuracy: 0.1)
        let audio = try await seconds(of: output, .audio)
        XCTAssertEqual(audio, before, accuracy: 0.1, "the card adds no sound")
    }

    func testEndCardOnAClipShorterThanTheCard() async throws {
        let source = try await makeSource(seconds: 1)
        let output = try await export(ExportPlan(source: source, format: .vertical, label: nil, endCard: .snagPlay))
        let after = try await seconds(of: output)
        XCTAssertEqual(after, 1 + EndCard.duration, accuracy: 0.1)
    }

    func testOrganizerCardFillsTheFrameWithItsColorAfterTheContent() async throws {
        let source = try await makeSource(seconds: 2)
        let logo = try StorageManager.saveOrganizerLogo(UIGraphicsImageRenderer(size: CGSize(width: 200, height: 80)).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 80))
        })
        logos.append(logo)
        let red = BrandColor(red: 0.85, green: 0.1, blue: 0.1)
        let card = EndCard.organizer(.init(name: "Hoops League", tagline: "Play hard", website: "hoopsleague.org", accent: red,
                                           logo: StorageManager.organizerLogoURL(filename: logo)))
        let label = LabelStep.LabelText(team: "Eagles", opponent: "Lakers", tournament: nil, date: .now)
        let output = try await export(ExportPlan(source: source, format: .vertical, label: label, watermark: true, endCard: card))
        let total = try await seconds(of: output)
        XCTAssertEqual(total, 2 + EndCard.duration, accuracy: 0.1, "a label and the mark don't change the card's length")

        // A corner of the card, away from the text: the accent color.
        let corner = CGRect(x: 20, y: 20, width: 60, height: 60)
        let onCard = try await meanColor(output, at: 2 + 1.0, in: corner)
        XCTAssertGreaterThan(onCard.r, 0.7)
        XCTAssertLessThan(onCard.g, 0.25)
        // The same corner during the content: the video, not the card.
        let during = try await meanColor(output, at: 1.0, in: corner)
        XCTAssertLessThan(during.r - during.g, 0.1)
        // The white logo is drawn above the middle of the card once the text has faded in.
        let logoArea = CGRect(x: 500, y: 600, width: 80, height: 260)
        let logoLevel = try await brightest(output, at: 2 + 1.2, in: CGRect(x: logoArea.minX, y: 1920 - logoArea.maxY,
                                                                          width: logoArea.width, height: logoArea.height))
        XCTAssertGreaterThan(logoLevel, 0.9, "the logo and name are drawn in the middle")
        // No mark on the card: it says "Made with" itself.
        let mark = try markFrame(canvas: ExportFormat.verticalRenderSize)
        let cardMark = try await meanColor(output, at: 2 + 1.0, in: CGRect(x: mark.minX, y: 1920 - mark.maxY, width: mark.width, height: mark.height))
        XCTAssertGreaterThan(cardMark.r - cardMark.g, 0.5, "the corner where the mark would be is plain card color")
    }

    func testEveryCardDrawsAtEveryShapeWithLongText() throws {
        let long = String(repeating: "Northwest Regional Invitational ", count: 4)
        let cards: [EndCard] = [.snagPlay, .organizer(.init(name: long, tagline: long, website: long, accent: .snagPlay, logo: nil))]
        for card in cards {
            for canvas in [CGSize(width: 1920, height: 1080), ExportFormat.verticalRenderSize, CGSize(width: 1080, height: 1080)] {
                let drawn = try XCTUnwrap(EndCardRenderer.images(for: card, canvas: canvas))
                XCTAssertEqual(drawn.background.extent, CGRect(origin: .zero, size: canvas))
                XCTAssertNotNil(drawn.content)
            }
        }
        let fitted = EndCardRenderer.fitted(long, size: 80, minSize: 48, weight: .bold, color: .white, maxWidth: 900)
        XCTAssertLessThanOrEqual(fitted.width, 900.5, "long names shrink, then end with …")
    }

    // MARK: None changes nothing

    func testNoneChangesNothingAboutTodaysPlans() {
        let source = URL(fileURLWithPath: "/tmp/clip.mov")
        let label = LabelStep.LabelText(team: "Eagles", opponent: nil, tournament: nil, date: .now)
        for format in ExportFormat.allCases {
            for label in [nil, label] {
                let today = ExportPlan(source: source, format: format, label: label, quality: .hd1080)
                let none = ExportPlan(source: source, format: format, label: label, quality: .hd1080, watermark: false, endCard: nil)
                XCTAssertNil(none.endCard)
                XCTAssertEqual(none.frameSteps.count, today.frameSteps.count)
                XCTAssertEqual(none.maxLongSide, today.maxLongSide)
                XCTAssertEqual(none.isUnchangedSource, today.isUnchangedSource)
            }
        }
        XCTAssertTrue(ExportPlan(source: source, format: .original, label: nil, endCard: nil).isUnchangedSource,
                      "plain Original keeps the fast path")
        XCTAssertNil(ExportPlan(source: source, format: .vertical, label: nil).maxLongSide, "plain Vertical keeps today's quality")
        XCTAssertFalse(ExportPlan(source: source, format: .original, label: nil, endCard: .snagPlay).isUnchangedSource)
        XCTAssertEqual(ExportPlan(source: source, format: .original, label: nil, quality: .hd1080, watermark: true).maxLongSide,
                       ExportPlan.cappedLongSide, "the mark re-makes the video, so the quality setting applies")
    }

    func testNoneExportsTheSameLengthAsBefore() async throws {
        let source = try await makeSource(seconds: 2)
        let output = try await export(ExportPlan(source: source, format: .vertical, label: nil, endCard: nil))
        let before = try await seconds(of: source)
        let after = try await seconds(of: output)
        XCTAssertEqual(after, before, accuracy: 0.05)
    }

    func testSessionsWithNoneAndNoMarkSaveAndShareTheClipItself() async throws {
        let source = try await makeSource(seconds: 1)
        let session = ClipExportSession(clipID: UUID(), source: source, endCardOptions: [.none, .snagPlay])
        XCTAssertTrue(session.plan(for: .original).isUnchangedSource)
        XCTAssertFalse(session.rendersOriginal)
        let share = ClipShareSession(clipID: UUID(), source: source, label: nil)
        XCTAssertFalse(share.addsLabel)
        XCTAssertFalse(share.needsRender)

        let marked = ClipShareSession(clipID: UUID(), source: source, label: nil, watermark: true)
        XCTAssertTrue(marked.addsLabel, "the mark makes Share render a copy")
        XCTAssertEqual(marked.additions, ["mark"])
    }

    func testCancellingAnEndCardExportLeavesNoFiles() async throws {
        let source = try await makeSource(seconds: 3)
        let output = tempURL("cancelled")
        let task = Task {
            try await ClipExtractor.exportForSharing(
                ExportPlan(source: source, format: .vertical, label: nil, watermark: true, endCard: .snagPlay), to: output
            ) { _ in }
        }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        do {
            try await task.value
        } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: StorageManager.partialURL(for: output).path))
    }
}
