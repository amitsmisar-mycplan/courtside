import AVFoundation
import CoreML
import Foundation

/// Serial, bounded, on-device ranking. No new suggestions, marks, exports or source writes.
/// The frozen model's score is evidence, not a calibrated probability of a made basket.
enum MomentVideoRanker {
    static let threshold = 0.7740465998649597
    static let version = "s3d-20261221-dfine2"
    struct Candidate: Sendable { let id: UUID; let seconds: Double; let audioScore: Double }
    struct Evidence: Sendable { let id: UUID; let score: Double }

    static func positive(_ score: Double?) -> Bool {
        guard let score, score.isFinite else { return false }
        return score >= threshold && score <= 1
    }

    static func rank(url: URL, duration: Double, candidates: [Candidate],
                     progress: @escaping @Sendable (Double) -> Void) async -> [Evidence] {
        let work = Task.detached(priority: .utility) { () -> [Evidence] in
            do { return try await scan(url: url, duration: duration, candidates: candidates, progress: progress) }
            catch { return [] } // Optional stage must never fail Find Moments.
        }
        return await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
    }

    static func loadModel(bundle: Bundle = .main) throws -> MLModel {
        guard let url = bundle.url(forResource: "MomentVerifier", withExtension: "mlmodelc") else {
            throw RankError.unavailable
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndGPU
        return try MLModel(contentsOf: url, configuration: configuration)
    }

    enum RankError: Error { case unavailable, frames, output }

    private static func scan(url: URL, duration: Double, candidates: [Candidate],
                             progress: @escaping @Sendable (Double) -> Void) async throws -> [Evidence] {
        guard !candidates.isEmpty, duration.isFinite, duration >= 1.5 else { return [] }
        try Task.checkCancellation()
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        let model = try loadModel()
        let locator = try HoopCropPreparer.loadModel()
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.04, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        defer { generator.cancelAllCGImageGeneration() }
        // Bound battery/memory work. Audio-only candidates outside this budget remain available.
        let selected = candidates.sorted {
            $0.audioScore == $1.audioScore ? $0.seconds < $1.seconds : $0.audioScore > $1.audioScore
        }.prefix(12)
        var evidence: [Evidence] = []
        for (index, candidate) in selected.enumerated() {
            try Task.checkCancellation()
            if ContinuousClock.now >= deadline || ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical { break }
            var best: Double?
            // Crowd reactions lag the action. Fixed windows; no event-label/timestamp oracle.
            for delay in [1.0, 2.5, 4.0] {
                let center = candidate.seconds - delay
                guard center >= 0.75, center + 0.75 <= duration else { continue }
                if ContinuousClock.now >= deadline { break }
                var frames: [CGImage] = [], boxes: [CGRect?] = []
                let tracker = HoopCropPreparer.Tracker()
                for i in 0..<16 {
                    try Task.checkCancellation()
                    guard ContinuousClock.now < deadline else { return evidence }
                    let time = CMTime(seconds: center - 0.75 + Double(i) * 0.1, preferredTimescale: 600)
                    let result = try await generator.image(at: time)
                    guard abs(result.actualTime.seconds - time.seconds) <= 0.08 else { throw RankError.frames }
                    let image = result.image
                    let box: CGRect?
                    do { box = try tracker.next(image, model: locator, deadline: deadline) }
                    catch HoopCropPreparer.PreparationError.budget { return evidence }
                    frames.append(image); boxes.append(box)
                    // Once five boxes are missing, the 12/16 visibility gate cannot pass.
                    if boxes.filter({ $0 == nil }).count > 4 { break }
                }
                guard let filled = HoopCropPreparer.fillMissing(boxes) else { continue }
                let input = try tensor(frames: frames, rims: filled)
                try Task.checkCancellation()
                let score = try predict(model: model, input: input)
                best = max(best ?? 0, score)
            }
            if let best, positive(best) { evidence.append(Evidence(id: candidate.id, score: best)) }
            progress(Double(index + 1) / Double(selected.count))
        }
        return evidence
    }

    static func predict(model: MLModel, input: MLMultiArray) throws -> Double {
        let features = try MLDictionaryFeatureProvider(dictionary: ["frames": MLFeatureValue(multiArray: input)])
        let output = try model.prediction(from: features)
        guard let array = output.featureValue(for: "evidence")?.multiArrayValue else { throw RankError.output }
        let score = array[0].doubleValue
        guard score.isFinite, (0...1).contains(score) else { throw RankError.output }
        return score
    }

    static func tensor(frames: [CGImage], rims: [CGRect]) throws -> MLMultiArray {
        guard frames.count == 16, rims.count == 16 else { throw RankError.frames }
        let input = try MLMultiArray(shape: [1, 3, 16, 224, 224], dataType: .float32)
        let pointer = input.dataPointer.bindMemory(to: Float.self, capacity: input.count)
        let strides = input.strides.map(\.intValue)
        for t in 0..<16 {
            try Task.checkCancellation()
            let image = frames[t]
            guard let rect = HoopCropPreparer.crop(rim: rims[t], frame: CGSize(width: image.width, height: image.height)),
                  let crop = image.cropping(to: rect) else { throw RankError.frames }
            let pixels = try HoopCropPreparer.rgbPixels(crop, width: 224, height: 224)
            for y in 0..<224 {
                for x in 0..<224 {
                    for c in 0..<3 {
                        pointer[c * strides[1] + t * strides[2] + y * strides[3] + x * strides[4]] =
                            (Float(pixels[(y * 224 + x) * 4 + c]) / 255 - HoopCropPreparer.means[c]) / HoopCropPreparer.deviations[c]
                    }
                }
            }
        }
        return input
    }
}
