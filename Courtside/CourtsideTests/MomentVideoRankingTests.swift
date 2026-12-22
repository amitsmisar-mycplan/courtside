import CoreML
import SwiftData
import UIKit
import XCTest
@testable import Courtside

@MainActor
final class MomentVideoRankingTests: XCTestCase {
    func testResearchCropGeometryAndEdgeClamping() throws {
        let crop = try XCTUnwrap(HoopCropPreparer.crop(rim: CGRect(x: 900, y: 400, width: 50, height: 10), frame: CGSize(width: 1920, height: 1080)))
        XCTAssertEqual(crop, CGRect(x: 835, y: 328, width: 180, height: 180))
        let edge = try XCTUnwrap(HoopCropPreparer.crop(rim: CGRect(x: 0, y: 0, width: 10, height: 3), frame: CGSize(width: 1920, height: 1080)))
        XCTAssertEqual(edge, CGRect(x: 0, y: 0, width: 112, height: 112))
        XCTAssertNil(HoopCropPreparer.crop(rim: CGRect(x: -1, y: 0, width: 10, height: 3), frame: CGSize(width: 1920, height: 1080)))
    }

    func testCropScalesWithDecodedResolutionAndFitsPortrait() throws {
        let full = CGRect(x: 900, y: 400, width: 50, height: 10)
        let half = CGRect(x: 450, y: 200, width: 25, height: 5)
        let crop = try XCTUnwrap(HoopCropPreparer.crop(rim: half, frame: CGSize(width: 960, height: 540)))
        let large = try XCTUnwrap(HoopCropPreparer.crop(rim: full, frame: CGSize(width: 1920, height: 1080)))
        XCTAssertEqual(crop.width * 2, large.width)
        XCTAssertEqual(crop.minY * 2, large.minY, accuracy: 1)
        XCTAssertNotNil(HoopCropPreparer.crop(rim: CGRect(x: 200, y: 300, width: 30, height: 5), frame: CGSize(width: 540, height: 960)))
    }

    func testVisibilityRequiresTwelveFramesAndDoesNotInventHoop() {
        let box = CGRect(x: 100, y: 100, width: 30, height: 5)
        XCTAssertNil(HoopCropPreparer.fillMissing(Array(repeating: nil, count: 16)))
        XCTAssertNil(HoopCropPreparer.fillMissing(Array(repeating: box, count: 11) + Array(repeating: nil, count: 5)))
        XCTAssertEqual(HoopCropPreparer.fillMissing(Array(repeating: box, count: 12) + Array(repeating: nil, count: 4)), Array(repeating: box, count: 16))
        XCTAssertFalse(HoopCropPreparer.compatible(box, box.offsetBy(dx: 100, dy: 0)))
    }

    func testThresholdRejectsInvalidAndNegativeEvidence() {
        for value: Double? in [nil, .nan, .infinity, -1, 0.7, 1.1] { XCTAssertFalse(MomentVideoRanker.positive(value)) }
        XCTAssertTrue(MomentVideoRanker.positive(MomentVideoRanker.threshold))
    }

    func testHoopSelectionRejectsAmbiguityAndTrackJumps() {
        let rim = CGRect(x: 200, y: 200, width: 30, height: 10)
        let other = rim.offsetBy(dx: 200, dy: 0)
        XCTAssertEqual(HoopCropPreparer.select([.init(box: rim, confidence: 0.8)], previous: nil), rim)
        XCTAssertNil(HoopCropPreparer.select([.init(box: rim, confidence: 0.8), .init(box: rim.offsetBy(dx: 20, dy: 0), confidence: 0.78)], previous: nil))
        XCTAssertEqual(HoopCropPreparer.select([.init(box: rim, confidence: 0.8), .init(box: rim.offsetBy(dx: 1, dy: 0), confidence: 0.78)], previous: nil), rim)
        XCTAssertNil(HoopCropPreparer.select([.init(box: other, confidence: 0.9)], previous: rim))
        XCTAssertNil(HoopCropPreparer.select([.init(box: rim, confidence: 0.6)], previous: nil))
    }

    func testAnchorNeedsConsecutiveConfirmationAndFailedRenewalClearsIt() {
        var validation = HoopCropPreparer.AnchorValidation()
        let rim = CGRect(x: 200, y: 200, width: 30, height: 6)
        XCTAssertNil(validation.accept(rim))
        XCTAssertEqual(validation.accept(rim.offsetBy(dx: 2, dy: 0)), rim.offsetBy(dx: 2, dy: 0))
        XCTAssertTrue(validation.confirmed)
        XCTAssertNil(validation.accept(nil), "failed detector renewal must discard a confident track")
        XCTAssertFalse(validation.confirmed)
        XCTAssertNil(validation.pending)
        XCTAssertNil(validation.accept(rim), "reacquisition needs two fresh anchors")
        XCTAssertNil(validation.accept(rim.offsetBy(dx: 200, dy: 0)), "a jump cannot confirm the prior hoop")
        validation.reset()
        XCTAssertNil(validation.pending)
    }

    func testSearchViewsCoverLandscapeAndPortraitWithoutLeavingFrame() {
        for size in [CGSize(width: 960, height: 540), CGSize(width: 541, height: 961)] {
            let regions = HoopCropPreparer.searchRegions(size: size)
            XCTAssertEqual(regions.count, 14)
            XCTAssertTrue(regions.allSatisfy { CGRect(origin: .zero, size: size).contains($0) })
            let rim = CGRect(x: size.width / 2, y: size.height / 2, width: 12, height: 3)
            XCTAssertTrue(regions.dropFirst(5).contains { $0.contains(rim) })
            let area = HoopCropPreparer.trackingArea(rim: rim, size: size)
            XCTAssertTrue(area.contains(rim))
            XCTAssertLessThan(area.midY, rim.midY, "track the static surround above the rim")
        }
    }

    func testRimAppearanceRejectsNeutralLinesAndMixedAnchorsAbstain() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let gray = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format).image { context in
            UIColor.gray.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }.cgImage!
        let rim = CGRect(x: 10, y: 10, width: 30, height: 6)
        XCTAssertFalse(try HoopCropPreparer.hasRimColor(gray, box: rim))
        XCTAssertTrue(try HoopCropPreparer.hasRimColor(makeImage(), box: rim))
        let boxes: [CGRect?] = Array(repeating: rim, count: 8) + Array(repeating: rim.offsetBy(dx: 200, dy: 0), count: 8)
        XCTAssertNil(HoopCropPreparer.fillMissing(boxes), "never classify a sequence assembled from different hoops")
    }

    func testExpiredCropBudgetStopsBeforeInference() throws {
        XCTAssertThrowsError(try HoopCropPreparer.checkBudget(ContinuousClock.now.advanced(by: .seconds(-1))))
        XCTAssertNoThrow(try HoopCropPreparer.checkBudget(nil))
    }

    func testStoreWithExistingSuggestionMigratesWithNilEvidence() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".store")
        defer {
            for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        }
        let id = UUID()
        do {
            let old = try ModelContainer(for: BeforeVideoRanking.SuggestedMoment.self,
                configurations: ModelConfiguration(url: url))
            old.mainContext.insert(BeforeVideoRanking.SuggestedMoment(id: id))
            try old.mainContext.save()
        }
        let migrated = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
            configurations: ModelConfiguration(url: url))
        let moment = try XCTUnwrap(migrated.mainContext.fetch(FetchDescriptor<SuggestedMoment>()).first)
        XCTAssertEqual(moment.id, id)
        XCTAssertEqual(moment.seconds, 123)
        XCTAssertEqual(moment.score, 4)
        XCTAssertEqual(moment.status, .dismissed)
        XCTAssertNil(moment.videoEvidence)
        XCTAssertNil(moment.videoEvidenceVersion)
    }

    func testBlankFrameAbstains() throws {
        let image = makeImage()
        XCTAssertNil(try HoopCropPreparer.locate(in: image, previous: nil, model: HoopCropPreparer.loadModel()))
    }

    func testTensorUsesRGBChannelTimeLayoutAndTopLeftOrigin() throws {
        let image = makeImage(split: true)
        let bytes = try HoopCropPreparer.rgbPixels(image, width: 224, height: 224)
        XCTAssertGreaterThan(bytes[0], 240, "top half must be red")
        XCTAssertLessThan(bytes[2], 10)
        XCTAssertGreaterThan(bytes[(223 * 224) * 4 + 2], 240, "bottom half must be blue")
        // 3.6 * rim width = entire image; crop clamps to zero in both axes.
        let rim = CGRect(x: 80, y: 80, width: 224 / 3.6, height: 8)
        let tensor = try MomentVideoRanker.tensor(frames: Array(repeating: image, count: 16), rims: Array(repeating: rim, count: 16))
        XCTAssertEqual(tensor.shape.map(\.intValue), [1, 3, 16, 224, 224])
        XCTAssertEqual(tensor[[0, 0, 0, 0, 0]].floatValue, (1 - 0.43216) / 0.22803, accuracy: 0.001)
        XCTAssertEqual(tensor[[0, 2, 15, 223, 0]].floatValue, (1 - 0.37645) / 0.216989, accuracy: 0.001)
    }

    func testPackagedModelMatchesFrozenZeroInput() throws {
        let model = try MomentVideoRanker.loadModel()
        let input = try MLMultiArray(shape: [1, 3, 16, 224, 224], dataType: .float32)
        input.dataPointer.initializeMemory(as: Float.self, repeating: 0, count: input.count)
        XCTAssertEqual(try MomentVideoRanker.predict(model: model, input: input), 0.018882399424910545, accuracy: 0.001)
    }

    func testMissingModelAndMissingVideoAreSafe() async throws {
        XCTAssertThrowsError(try MomentVideoRanker.loadModel(bundle: Bundle(for: Self.self)))
        let result = await MomentVideoRanker.rank(url: URL(fileURLWithPath: "/unavailable-video.mov"), duration: 60,
            candidates: [.init(id: UUID(), seconds: 10, audioScore: 4)], progress: { _ in })
        XCTAssertTrue(result.isEmpty)
    }

    func testCancelledVideoWorkReturnsNoEvidence() async {
        let task = Task {
            await MomentVideoRanker.rank(url: URL(fileURLWithPath: "/unavailable-video.mov"), duration: 60,
                candidates: [.init(id: UUID(), seconds: 10, audioScore: 4)], progress: { _ in })
        }
        task.cancel()
        let result = await task.value
        XCTAssertTrue(result.isEmpty)
    }

    func testRankingPreservesAudioAndDecisionsAndAllowsChronologicalReview() throws {
        let container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let part = GamePart(index: 0, videoFilename: "ranking-test.mov", durationSeconds: 600, videoFileSize: 1, recordedAt: .now)
        context.insert(part)
        let moments = [30.0, 90, 150].map { SuggestedMoment(seconds: $0, score: 4, sound: .cheering) }
        for moment in moments { context.insert(moment); moment.part = part }
        moments[1].status = .dismissed
        try context.save()
        MomentFinder.apply([.init(id: moments[2].id, score: 0.9), .init(id: moments[1].id, score: 0.95),
                            .init(id: moments[0].id, score: .nan)], to: part, context: context)
        XCTAssertNil(moments[1].videoEvidence)
        XCTAssertNil(moments[0].videoEvidence)
        XCTAssertEqual(moments.map(\.score), [4, 4, 4])
        let session = MomentReviewSession(part: part, context: context, loopsPreview: false)
        XCTAssertEqual(session.visibleMoments.map(\.seconds), [150, 30])
        session.select(moments[2])
        session.selectNext()
        XCTAssertEqual(session.selectedID, moments[0].id)
        session.order = .time
        XCTAssertEqual(session.visibleMoments.map(\.seconds), [30, 150])
        moments[2].videoEvidenceVersion = "old-model"
        session.order = .suggested
        XCTAssertEqual(session.visibleMoments.map(\.seconds), [30, 150])
        XCTAssertEqual(moments[1].status, .dismissed)
    }

    private func makeImage(split: Bool = false) -> CGImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 224, height: 224), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 224, height: 224))
            if split { UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 112, width: 224, height: 112)) }
        }.cgImage!
    }
}

private enum BeforeVideoRanking {
    @Model final class SuggestedMoment {
        enum Status: String, Codable { case pending, accepted, dismissed }
        enum Sound: String, Codable { case cheering, applause, shouting, crowd, loud }
        var id: UUID
        var seconds: Double
        var score: Double
        var status: Status
        var sound: Sound
        var createdAt: Date
        var markID: UUID?
        init(id: UUID) {
            self.id = id; seconds = 123; score = 4; status = .dismissed; sound = .cheering; createdAt = .now
        }
    }
}
