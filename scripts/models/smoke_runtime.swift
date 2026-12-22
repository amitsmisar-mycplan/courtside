// Read-only smoke check: manifest JSON, HoopLocator.mlpackage, MomentVerifier.mlpackage.
// Compile with the app's HoopCropPreparer.swift and MomentVideoRanker.swift.
// Uses the first three distinct training clips only. Counts preparation, not correctness.
import AVFoundation
import Foundation
import CoreML
@main struct Smoke {
    static func main() async throws {
        let compiled = try await MLModel.compileModel(at: URL(fileURLWithPath: CommandLine.arguments[2]))
        let configuration = MLModelConfiguration(); configuration.computeUnits = .cpuAndGPU
        let model = try MLModel(contentsOf: compiled, configuration: configuration)
        let verifierURL = try await MLModel.compileModel(at: URL(fileURLWithPath: CommandLine.arguments[3]))
        let verifier = try MLModel(contentsOf: verifierURL, configuration: configuration)
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let manifest = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let sequences = manifest["sequences"] as! [[String: Any]]
        var seen = Set<String>()
        for sequence in sequences where sequence["partition"] as? String == "train" {
            let clip = sequence["clip_id"] as! String
            guard seen.insert(clip).inserted else { continue }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: sequence["video_path"] as! String)))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 960, height: 960)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.04, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
            let tracker = HoopCropPreparer.Tracker()
            var count = 0
            var frames: [CGImage] = [], boxes: [CGRect?] = []
            for time in sequence["frame_times"] as! [Double] {
                let result = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
                guard abs(result.actualTime.seconds - time) <= 0.08 else { throw MomentVideoRanker.RankError.frames }
                let image = result.image
                let box = try tracker.next(image, model: model)
                if box != nil { count += 1 }
                frames.append(image); boxes.append(box)
            }
            print("\(clip): \(count)/16 localized")
            if let filled = HoopCropPreparer.fillMissing(boxes) {
                let tensor = try MomentVideoRanker.tensor(frames: frames, rims: filled)
                let score = try MomentVideoRanker.predict(model: verifier, input: tensor)
                print("verifier evidence: \(score), boost: \(MomentVideoRanker.positive(score))")
            } else { print("audio-only fallback") }
            if seen.count >= 3 { break }
        }
    }
}
