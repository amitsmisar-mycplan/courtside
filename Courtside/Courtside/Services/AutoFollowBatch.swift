import CoreGraphics
import Foundation
import OSLog

/// Vertical framing for several clips at once, with nobody aiming them (decisions 0033 and 0042): a
/// 9:16 reel's clips (0038) and the Mac's Vertical folder exports. One implementation for both, so a
/// reel clip and a folder-exported clip with the same scan come out framed the same way.
///
/// Each landscape clip is framed at Medium (decision 0032). A clip that follows the action uses its
/// saved motion scan, or is scanned first (the scan is saved for next time); a scan that fails leaves
/// that clip centered. A clip with stored aim points (phone or Mac, by hand or auto) uses them.
@MainActor
enum AutoFollowBatch {
    typealias Scan = @Sendable (URL, @escaping @Sendable (Double) -> Void) async throws -> [MotionSample]

    /// A clip to find the action in.
    struct Clip: Sendable {
        let clipID: UUID
        let source: URL
    }

    private static let log = Logger(subsystem: "Courtside", category: "AutoFollow")

    /// The zoom a batch frames at: Medium, held to what the clip's resolution allows.
    static func zoom(videoSize: CGSize) -> Double {
        FramingPreset.medium.zoom(videoSize: videoSize)
    }

    /// Each clip's motion, in order: its saved scan, or a new scan (saved), or nil when the scan
    /// failed. `report(clip, count, progress)` says which of the clips without a saved scan is being
    /// scanned, counting only those, as "Finding the action… clip 3 of 8".
    static func samples(
        for clips: [Clip], scan: Scan, report: @escaping @MainActor @Sendable (Int, Int, Double) -> Void
    ) async throws -> [[MotionSample]?] {
        var found = clips.map { StorageManager.loadMotionScan(forClipID: $0.clipID, source: $0.source) }
        let count = found.filter { $0 == nil }.count
        // Progress arrives from the scan's thread; only the clip being scanned may report.
        let current = Current()
        defer { current.number = 0 }
        var scanned = 0
        for index in clips.indices {
            try Task.checkCancellation()
            guard found[index] == nil else { continue }
            let clip = clips[index]
            scanned += 1
            let number = scanned
            current.number = number
            report(number, count, 0)
            let forward: @Sendable (Double) -> Void = { value in
                Task { @MainActor in
                    if current.number == number { report(number, count, value) }
                }
            }
            do {
                let samples = try await scan(clip.source, forward)
                StorageManager.saveMotionScan(samples, forClipID: clip.clipID, source: clip.source)
                found[index] = samples
            } catch {
                try Task.checkCancellation()
                log.error("Auto-follow scan failed for a clip: \(error.localizedDescription, privacy: .public)")
            }
        }
        try Task.checkCancellation()
        return found
    }

    /// Medium, following `samples` (decision 0033); centered when there are none. An aim that never
    /// moves becomes the framing's center, with no path.
    static func following(_ samples: [MotionSample]?, videoSize: CGSize) -> (framing: VerticalFraming, aim: AimPath?) {
        let zoom = zoom(videoSize: videoSize)
        var framing = VerticalFraming(zoom: zoom).clamped(videoSize: videoSize)
        guard let samples else { return (framing, nil) }
        let path = AimPath(keys: AutoAim.keys(from: samples, zoom: zoom, videoSize: videoSize))
        guard path.isStatic else { return (framing, path) }
        if let center = path.keys.first?.center { framing = VerticalFraming(zoom: zoom, center: center).clamped(videoSize: videoSize) }
        return (framing, nil)
    }

    /// Medium, aimed by a clip's stored points (on the exported file's timeline), as the phone's
    /// editor would export them at that zoom.
    static func stored(_ keys: [AimPath.Key], videoSize: CGSize) -> (framing: VerticalFraming, aim: AimPath?) {
        let zoom = zoom(videoSize: videoSize)
        let center = keys.first?.center ?? CGPoint(x: 0.5, y: 0.5)
        return (VerticalFraming(zoom: zoom, center: center).clamped(videoSize: videoSize), AimPath(keys: keys))
    }

    @MainActor private final class Current {
        var number = 0
    }
}
