import CoreGraphics
import Foundation
import CoreML
import Vision

/// Conservative automatic preparation for the frozen verifier (0049). The retained D-FINE
/// detector localizes rims, not made baskets. Ambiguous or inconsistent detections abstain.
/// All geometry here uses upright pixels with a top-left origin, including portrait video.
enum HoopCropPreparer {
    static let frameCount = 16
    static let means: [Float] = [0.43216, 0.394666, 0.37645]
    static let deviations: [Float] = [0.22803, 0.22145, 0.216989]

    static func crop(rim: CGRect, frame: CGSize) -> CGRect? {
        guard frame.width > 0, frame.height > 0, rim.width >= 1, rim.height >= 1,
              [rim.minX, rim.minY, rim.width, rim.height].allSatisfy(\.isFinite),
              CGRect(origin: .zero, size: frame).contains(rim) else { return nil }
        // Research minimum was 112 pixels in 1920-wide footage; scale with decoded resolution.
        let side = max(112 * frame.width / 1920, 3.6 * rim.width).rounded(.toNearestOrEven)
        guard side >= 1, side <= min(frame.width, frame.height) else { return nil }
        let rimY = rim.minY + (rim.height > 0.75 * rim.width ? 0.2 : 0.5) * rim.height
        let x = min(max((rim.midX - side / 2).rounded(.toNearestOrEven), 0), frame.width - side)
        let y = min(max((rimY + 0.25 * rim.width - side / 2).rounded(.toNearestOrEven), 0), frame.height - side)
        return CGRect(x: x, y: y, width: side, height: side)
    }

    static func fillMissing(_ boxes: [CGRect?]) -> [CGRect]? {
        guard boxes.count == frameCount else { return nil }
        let valid = boxes.indices.filter { boxes[$0] != nil }
        guard valid.count >= 12 else { return nil }
        // Do not join crops from different anchors across a loss/reacquisition gap.
        for (a, b) in zip(valid, valid.dropFirst()) {
            guard compatible(boxes[a]!, boxes[b]!) else { return nil }
        }
        return boxes.indices.map { i in
            boxes[i] ?? boxes[valid.min { abs($0 - i) < abs($1 - i) }!]!
        }
    }

    static func compatible(_ a: CGRect, _ b: CGRect) -> Bool {
        let ratio = b.width / a.width
        return (0.7...1.4).contains(ratio) && hypot(a.midX - b.midX, a.midY - b.midY) <= a.width
    }

    struct Detection { let box: CGRect; let confidence: Double }

    static func select(_ detections: [Detection], previous: CGRect?) -> CGRect? {
        let candidates = detections.filter { detection in
            detection.confidence.isFinite && detection.confidence >= 0.65 && detection.confidence <= 1 &&
            detection.box.width >= 6 && detection.box.height >= 2 &&
            (1.5...8).contains(detection.box.width / detection.box.height) &&
            (previous.map { prior in compatible(prior, detection.box) } ?? true)
        }.sorted { $0.confidence > $1.confidence }
        var distinct: [Detection] = []
        for candidate in candidates {
            let duplicate = distinct.contains { other in
                let intersection = other.box.intersection(candidate.box)
                let area = intersection.isNull ? 0 : intersection.width * intersection.height
                let sameCenter = hypot(other.box.midX - candidate.box.midX, other.box.midY - candidate.box.midY) < 0.5 * min(other.box.width, candidate.box.width)
                return sameCenter || area / (other.box.width * other.box.height + candidate.box.width * candidate.box.height - area) > 0.5
            }
            if !duplicate { distinct.append(candidate) }
        }
        guard let first = distinct.first else { return nil }
        // Start with the strongest rim hypothesis. Once tracking, ambiguous nearby boxes
        // abstain rather than shifting the crop. Distant hoops are separate hypotheses;
        // this does not claim to know which hoop the players are attacking.
        if distinct.count > 1 && compatible(first.box, distinct[1].box) &&
            first.confidence - distinct[1].confidence < 0.15 { return nil }
        return first.box
    }

    static func loadModel(bundle: Bundle = .main) throws -> MLModel {
        guard let url = bundle.url(forResource: "HoopLocator", withExtension: "mlmodelc") else {
            throw PreparationError.model
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndGPU
        return try MLModel(contentsOf: url, configuration: configuration)
    }

    /// Fixed, label-independent views recover rims that are too small in a whole-frame resize.
    static func searchRegions(size: CGSize) -> [CGRect] {
        var regions = [CGRect(origin: .zero, size: size)]
        for y in [0.0, 0.375] { for x in [0.0, 0.375] {
            regions.append(CGRect(x: x * size.width, y: y * size.height,
                width: 0.625 * size.width, height: 0.625 * size.height).integral)
        }}
        for row in 0..<3 { for column in 0..<3 {
            regions.append(CGRect(x: CGFloat(column) * size.width / 3,
                y: CGFloat(row) * size.height / 3, width: size.width / 3, height: size.height / 3).integral)
        }}
        return regions.map { $0.intersection(CGRect(origin: .zero, size: size)) }
    }

    static func checkBudget(_ deadline: ContinuousClock.Instant?) throws {
        try Task.checkCancellation()
        if let deadline, ContinuousClock.now >= deadline { throw PreparationError.budget }
    }

    static func locate(in image: CGImage, previous: CGRect?, model: MLModel,
                       deadline: ContinuousClock.Instant? = nil) throws -> CGRect? {
        guard try hasDetail(rgbPixels(image, width: 64, height: 64)) else { return nil }
        var detections: [Detection] = []
        for region in searchRegions(size: CGSize(width: image.width, height: image.height)) {
            try checkBudget(deadline)
            // During renewal, only search views containing the tracked rim plus a margin.
            if let previous, !region.contains(previous.insetBy(dx: -previous.width, dy: -previous.width)) { continue }
            guard let tile = image.cropping(to: region) else { continue }
            for detection in try proposals(in: tile, model: model) {
                let box = detection.box.offsetBy(dx: region.minX, dy: region.minY)
                // A visible rim should be elongated. Near-square patches (faces, lettering)
                // cannot anchor a track, even if the detector gives them a high score.
                guard (2.5...8).contains(box.width / box.height),
                      box.width <= Double(image.width) * 0.2,
                      box.height <= Double(image.height) * 0.2 else { continue }
                guard try hasRimColor(image, box: box) else { continue }
                detections.append(Detection(box: box, confidence: detection.confidence))
            }
        }
        try checkBudget(deadline)
        return select(detections, previous: previous)
    }

    /// Conservative appearance gate for orange/red painted rims. Other rim colors abstain.
    /// This rejects pale floor lines and gray lettering; it is not sufficient on its own.
    static func hasRimColor(_ image: CGImage, box: CGRect) throws -> Bool {
        guard let patch = image.cropping(to: box.integral) else { return false }
        let pixels = try rgbPixels(patch, width: patch.width, height: patch.height)
        var colored = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]), g = Double(pixels[i + 1]), b = Double(pixels[i + 2])
            if r > 65 && r > 1.2 * g && r > 1.2 * b { colored += 1 }
        }
        return Double(colored) / Double(patch.width * patch.height) >= 0.15
    }

    private static func proposals(in image: CGImage, model: MLModel) throws -> [Detection] {
        let bytes = try rgbPixels(image, width: 640, height: 640)
        guard hasDetail(bytes) else { return [] }
        let input = try MLMultiArray(shape: [1, 3, 640, 640], dataType: .float32)
        let pointer = input.dataPointer.bindMemory(to: Float.self, capacity: input.count)
        let strides = input.strides.map(\.intValue)
        for y in 0..<640 {
            for x in 0..<640 {
                for c in 0..<3 { pointer[c * strides[1] + y * strides[2] + x * strides[3]] = Float(bytes[(y * 640 + x) * 4 + c]) / 255 }
            }
        }
        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["pixels": MLFeatureValue(multiArray: input)]))
        guard let logits = output.featureValue(for: "logits")?.multiArrayValue,
              let boxes = output.featureValue(for: "boxes")?.multiArrayValue,
              logits.shape.map(\.intValue) == [1, 300, 3], boxes.shape.map(\.intValue) == [1, 300, 4] else { throw PreparationError.model }
        let width = Double(image.width), height = Double(image.height)
        var detections: [Detection] = []
        for i in 0..<300 {
            let score = 1 / (1 + exp(-logits[[0, NSNumber(value: i), 1]].doubleValue))
            guard score >= 0.65 else { continue }
            let values = (0..<4).map { boxes[[0, NSNumber(value: i), NSNumber(value: $0)]].doubleValue }
            guard values.allSatisfy(\.isFinite), values[2] > 0, values[3] > 0 else { continue }
            let box = CGRect(x: (values[0] - values[2] / 2) * width, y: (values[1] - values[3] / 2) * height,
                             width: values[2] * width, height: values[3] * height)
            guard values[2] <= 0.2, values[3] <= 0.2,
                  CGRect(x: 0, y: 0, width: width, height: height).contains(box) else { continue }
            detections.append(Detection(box: box, confidence: score))
        }
        return detections
    }

    /// A detector anchor must repeat on consecutive frames before it can supply crops.
    /// Visual tracking is provisional and expires at the next mandatory detector renewal.
    struct AnchorValidation {
        private(set) var pending: CGRect?
        private(set) var confirmed = false
        mutating func reset() { pending = nil; confirmed = false }
        mutating func accept(_ detected: CGRect?) -> CGRect? {
            guard let detected else { reset(); return nil }
            let matches = pending.map { compatible($0, detected) } ?? false
            pending = detected
            confirmed = matches
            return matches ? detected : nil
        }
    }

    /// Track a tight, static surround above the rim instead of the large action crop.
    static func trackingArea(rim: CGRect, size: CGSize) -> CGRect {
        CGRect(x: rim.midX - 2 * rim.width, y: rim.midY - 2 * rim.width,
               width: 4 * rim.width, height: 2.5 * rim.width)
            .intersection(CGRect(origin: .zero, size: size))
    }

    /// Failed renewal invalidates even a high-confidence Vision track.
    final class Tracker {
        private var handler = VNSequenceRequestHandler()
        private var trackingRequest: VNTrackObjectRequest?
        private var observation: VNDetectedObjectObservation?
        private var rim: CGRect?
        private var frameSize: CGSize?
        private var frameIndex = 0
        private var validation = AnchorValidation()
        private func reset() {
            observation = nil; trackingRequest = nil; rim = nil
            handler = VNSequenceRequestHandler(); validation.reset()
        }

        func next(_ image: CGImage, model: MLModel,
                  deadline: ContinuousClock.Instant? = nil) throws -> CGRect? {
            try checkBudget(deadline)
            guard try hasDetail(rgbPixels(image, width: 64, height: 64)) else {
                reset(); return nil
            }
            let size = CGSize(width: image.width, height: image.height)
            defer { frameIndex += 1 }
            if frameSize != size { reset(); frameSize = size }
            var tracked: CGRect?
            if let old = observation, let prior = rim, let request = trackingRequest {
                request.inputObservation = old
                try handler.perform([request], on: image)
                if let next = request.results?.first as? VNDetectedObjectObservation, next.confidence >= 0.7 {
                    let from = Self.pixels(old.boundingBox, size: size)
                    let to = Self.pixels(next.boundingBox, size: size)
                    let mapped = CGRect(x: to.minX + (prior.minX - from.minX) * to.width / from.width,
                        y: to.minY + (prior.minY - from.minY) * to.height / from.height,
                        width: prior.width * to.width / from.width, height: prior.height * to.height / from.height)
                    if compatible(prior, mapped), crop(rim: mapped, frame: size) != nil {
                        tracked = mapped; observation = next; rim = mapped
                    }
                }
            }
            if observation == nil || frameIndex % 4 == 0 || tracked == nil {
                let proposal = try locate(in: image, previous: tracked ?? validation.pending, model: model, deadline: deadline)
                guard let accepted = validation.accept(proposal) else {
                    observation = nil; trackingRequest = nil; rim = nil
                    return nil
                }
                let detected = accepted
                let area = trackingArea(rim: detected, size: size)
                if area.width > 0 && area.height > 0 {
                    rim = detected
                    observation = VNDetectedObjectObservation(boundingBox: CGRect(x: area.minX / size.width,
                        y: 1 - area.maxY / size.height, width: area.width / size.width, height: area.height / size.height))
                    // Seed the persistent tracking request with the anchor frame itself.
                    handler = VNSequenceRequestHandler()
                    let request = VNTrackObjectRequest(detectedObjectObservation: observation!)
                    request.trackingLevel = .accurate
                    try handler.perform([request], on: image)
                    trackingRequest = request
                    return detected
                }
            }
            if tracked == nil { reset() }
            return tracked
        }

        private static func pixels(_ rect: CGRect, size: CGSize) -> CGRect {
            CGRect(x: rect.minX * size.width, y: (1 - rect.maxY) * size.height,
                   width: rect.width * size.width, height: rect.height * size.height)
        }
    }

    /// The detector can hallucinate rims on a blank frame. Reject fades/covered lenses before
    /// detection or tracking; this is an image-quality gate, not evidence of a made basket.
    private static func hasDetail(_ bytes: [UInt8]) -> Bool {
        var sum = 0.0, square = 0.0, count = 0.0
        for p in stride(from: 0, to: bytes.count, by: 64) {
            let value = (Double(bytes[p]) + Double(bytes[p + 1]) + Double(bytes[p + 2])) / 3
            sum += value; square += value * value; count += 1
        }
        return count > 0 && square / count - pow(sum / count, 2) >= 16
    }

    enum PreparationError: Error { case pixels, model, budget }

    /// Explicit top-left RGBA byte order. Shared by localization and model normalization.
    static func rgbPixels(_ image: CGImage, width: Int, height: Int) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { memory -> Bool in
            guard let context = CGContext(data: memory.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw PreparationError.pixels }
        return bytes
    }
}
