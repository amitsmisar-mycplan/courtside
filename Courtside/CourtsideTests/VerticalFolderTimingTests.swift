import AVFoundation
import XCTest
@testable import Courtside

/// Times the Mac's Vertical folder export (decision 0042) on 4K clips: the motion scan and the
/// 1080×1920 render with the SnagPlay mark, per clip. Skipped unless `COURTSIDE_VERTICAL_TIMING`
/// is set (pass it to `xcodebuild` as `TEST_RUNNER_COURTSIDE_VERTICAL_TIMING=1`). The clips are made
/// here: 13 s of 3840×2160 at 30 fps, a bright block crossing a banded court, so the scan has
/// something to follow. Everything is written to temporary folders and removed. Results print as
/// `VERTICAL|` lines.
@MainActor
final class VerticalFolderTimingTests: XCTestCase {
    private static let size = CGSize(width: 3840, height: 2160)

    func testVerticalFolderExportTimes() async throws {
        guard ProcessInfo.processInfo.environment["COURTSIDE_VERTICAL_TIMING"] != nil else {
            throw XCTSkip("Set TEST_RUNNER_COURTSIDE_VERTICAL_TIMING=1 to time Vertical folder exports of 4K clips.")
        }
        StorageManager.prepareDirectories()
        let root = FileManager.default.temporaryDirectory.appending(path: "VerticalTiming-\(UUID().uuidString)", directoryHint: .isDirectory)
        let suite = "VerticalTiming-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        var sources: [URL] = []
        var items: [FolderExportSession.Item] = []
        defer {
            try? FileManager.default.removeItem(at: root)
            sources.forEach { try? FileManager.default.removeItem(at: $0) }
            items.forEach { StorageManager.removeExports(forClipID: $0.clipID); StorageManager.removeMotionScans(forClipID: $0.clipID) }
            defaults.removePersistentDomain(forName: suite)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let folder = ExportFolder(defaults: defaults)
        try folder.choose(root)

        for index in 0..<3 {
            let url = FileManager.default.temporaryDirectory.appending(path: "vertical-timing-\(UUID().uuidString).mov")
            sources.append(url)
            try await Self.makeClip(at: url, seconds: 13, fps: 30, start: 0.15 + Double(index) * 0.1)
            items.append(FolderExportSession.Item(clipID: UUID(), source: url, label: nil, folderName: "Timing", filename: "Clip \(index + 1)"))
        }

        // Scan and render, as the founder's first Vertical export of these clips would.
        var renderTimes: [Double] = []
        let session = FolderExportSession(items: items, quality: .full, watermark: true, format: .vertical, folder: folder,
                                          freeSpace: { _ in .max },
                                          render: { plan, destination, progress in
                                              let start = Date()
                                              try await ClipExtractor.exportForSharing(plan, to: destination, progress: progress)
                                              renderTimes.append(Date().timeIntervalSince(start))
                                          })
        let first = Date()
        session.start()
        await session.finish()
        let total = Date().timeIntervalSince(first)
        XCTAssertEqual(session.phase, .finished)
        let scanTotal = total - renderTimes.reduce(0, +)
        print("VERTICAL|first export, 3 clips|total \(Self.seconds(total))|scans \(Self.seconds(scanTotal))|renders \(renderTimes.map(Self.seconds))")

        // Again, with the scans saved: renders only.
        renderTimes = []
        let again = Date()
        session.start()
        await session.finish()
        print("VERTICAL|again, scans saved|total \(Self.seconds(Date().timeIntervalSince(again)))|renders \(renderTimes.map(Self.seconds))")
        XCTAssertEqual(session.phase, .finished)
        for file in session.exported {
            let size = try await SlowMoComposer.displaySize(of: file)
            XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        }
    }

    private static func seconds(_ value: Double) -> String { String(format: "%.1fs", value) }

    /// Banded gray court with a bright block that crosses from `start` (share of the width) to the
    /// right and back. HEVC, so the file is about the size of real 4K footage per second of plain court.
    private static func makeClip(at url: URL, seconds: Int, fps: Int, start: Double) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        let width = Int(size.width), height = Int(size.height)
        var court = [UInt8](repeating: 255, count: width * 4)
        for x in 0..<width {
            let value = UInt8(60 + (x * 8 / width) * 12)
            court[x * 4] = value; court[x * 4 + 1] = value; court[x * 4 + 2] = value
        }
        let block = 320
        let frames = seconds * fps
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            let pixels = buffer!
            CVPixelBufferLockBaseAddress(pixels, [])
            let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
            let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
            // Across and back once over the clip.
            let phase = Double(frame) / Double(frames)
            let share = start + (0.8 - start) * (phase < 0.5 ? phase * 2 : (1 - phase) * 2)
            let left = min(max(Int(share * Double(width)) - block / 2, 0), width - block)
            var player = court
            for x in left..<(left + block) {
                player[x * 4] = 240; player[x * 4 + 1] = 240; player[x * 4 + 2] = 240
            }
            for y in 0..<height {
                let row = y >= height / 2 - block && y < height / 2 + block ? player : court
                row.withUnsafeBytes { (base + y * rowBytes).update(from: $0.bindMemory(to: UInt8.self).baseAddress!, count: width * 4) }
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }
}
