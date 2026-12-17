import Foundation
import OSLog
import SwiftData

/// Sharing one clip. With the game label, the SnagPlay mark or an end card, the Original is rendered
/// first through `ClipExtractor` (same plan and pipeline as Save to Photos), then shared and kept in
/// `LabelledExportCache` for next time (decisions 0021 and 0037). With none of them the clip file
/// itself is shared at once, as before (decision 0020). The end card is the one last picked in
/// Save to Photos: Share has no choices of its own.
@MainActor @Observable
final class ClipShareSession: Identifiable {
    enum Phase: Equatable {
        case idle
        /// Rendering the labelled copy.
        case preparing
        /// The share sheet is open.
        case sharing
        case finished
        case cancelled
        case failed(String)
    }

    private static let log = Logger(subsystem: "Courtside", category: "Share")

    let id = UUID()
    let clipID: UUID
    /// The file being shared: the clip, or its slow-mo version when that's the one showing.
    let source: URL
    /// The game label to burn in, or nil when the setting is Off or the game has no label text.
    let label: LabelStep.LabelText?
    let playerLowerThird: PlayerLowerThird?
    /// Resolution of the rendered copy (decisions 0021 and 0037); no effect when nothing is drawn.
    let quality: LabelledExportQuality
    /// The SnagPlay mark in the corner (decision 0037).
    let watermark: Bool
    /// The closing card, or nil for none.
    let endCard: EndCard?
    private(set) var phase: Phase = .idle
    private(set) var progress: Double = 0
    /// When the render started, for the elapsed time on screen.
    private(set) var renderStartedAt: Date?

    @ObservationIgnored private let sharer: FileSharing
    @ObservationIgnored private var task: Task<Void, Never>?

    init(
        clipID: UUID,
        source: URL,
        label: LabelStep.LabelText?,
        quality: LabelledExportQuality = LabelSettings.labelledQuality,
        playerLowerThird: PlayerLowerThird? = nil,
        watermark: Bool = false,
        endCard: EndCard? = nil,
        sharer: FileSharing = SystemFileSharing()
    ) {
        self.clipID = clipID
        self.source = source
        self.label = label
        self.playerLowerThird = playerLowerThird
        self.quality = quality
        self.watermark = watermark
        self.endCard = endCard
        self.sharer = sharer
    }

    /// The session for a stored clip, with today's settings: label, mark, and the end card last
    /// picked in Save to Photos (None when that organizer has been deleted).
    convenience init(clip: Clip, source: URL, context: ModelContext) {
        let options = EndCardOption.all(organizers: Organizer.all(in: context))
        self.init(
            clipID: clip.id,
            source: source,
            label: .forExport(game: clip.game),
            playerLowerThird: .forExport(player: clip.player),
            watermark: BrandingSettings.showsWatermark(),
            endCard: EndCardOption.resolve(BrandingSettings.lastEndCard(), in: options).card
        )
    }

    /// True when the shared file is a rendered copy (label, mark or end card), not the clip itself.
    var addsLabel: Bool { !plan.isUnchangedSource }

    /// What the copy adds, for the sheet's wording: "label", "mark", "end card".
    var additions: [String] {
        (label != nil ? ["label"] : []) + (playerLowerThird != nil ? ["player banner"] : []) + (watermark ? ["mark"] : []) + (endCard != nil ? ["end card"] : [])
    }

    /// True when the labelled copy still has to be made: the progress sheet is shown only then.
    var needsRender: Bool { addsLabel && cacheKey.flatMap(LabelledExportCache.shared.file(for:)) == nil }

    /// Original format only: Share has no format choice.
    var plan: ExportPlan {
        ExportPlan(source: source, format: .original, label: label, quality: quality, watermark: watermark, endCard: endCard, playerLowerThird: playerLowerThird)
    }

    private var cacheKey: LabelledExportCache.Key? {
        guard !plan.isUnchangedSource else { return nil }
        return LabelledExportCache.Key(clipID: clipID, source: .init(source), format: .original, label: label, quality: quality,
                                       watermark: watermark, endCard: endCard, playerLowerThird: playerLowerThird)
    }

    var isBusy: Bool { phase == .preparing || phase == .sharing }

    func start() {
        guard phase == .idle else { return }
        task = Task { await run() }
    }

    /// Stops the render; the partial file is removed and nothing is shared.
    func cancel() {
        guard phase == .preparing else { return }
        task?.cancel()
    }

    /// Waits for the share to end (tests).
    func finish() async {
        await task?.value
    }

    private func run() async {
        let plan = plan
        guard !plan.isUnchangedSource else {
            // Nothing to render: share the clip itself, no temporary file.
            phase = .sharing
            await sharer.share(source)
            phase = .finished
            return
        }

        if let key = cacheKey, let cached = LabelledExportCache.shared.file(for: key) {
            // Same clip, label and quality as last time: share the copy already made.
            phase = .sharing
            await sharer.share(cached)
            phase = .finished
            return
        }

        phase = .preparing
        renderStartedAt = .now
        let destination = StorageManager.makeExportURL(clipID: clipID, format: .original)
        do {
            try await ClipExtractor.exportForSharing(plan, to: destination) { [weak self] value in
                self?.progress = value
            }
        } catch is CancellationError {
            StorageManager.removeExport(at: destination)
            phase = .cancelled
            return
        } catch {
            StorageManager.removeExport(at: destination)
            Self.log.error("Labelled share render failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed(error.localizedDescription)
            return
        }
        guard !Task.isCancelled else {
            StorageManager.removeExport(at: destination)
            phase = .cancelled
            return
        }
        // Kept for the next share or save of this clip; deleting the clip or relaunching removes it.
        if let key = cacheKey {
            LabelledExportCache.shared.store(destination, for: key)
        }
        phase = .sharing
        await sharer.share(destination)
        phase = .finished
    }
}
