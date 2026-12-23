import CoreGraphics
import Foundation
import OSLog
import SwiftData

/// What a folder export makes of each clip (decision 0042): Original, Vertical, or a file of each.
enum FolderExportFormat: String, CaseIterable, Identifiable {
    case original
    case vertical
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: "Original (16:9)"
        case .vertical: "Vertical (9:16)"
        case .both: "Both"
        }
    }

    /// The files each clip becomes, in the order they're made.
    var formats: [ExportFormat] {
        switch self {
        case .original: [.original]
        case .vertical: [.vertical]
        case .both: [.original, .vertical]
        }
    }
}

/// The folder export's remembered format (decision 0042): Original until another is picked; and its
/// Vertical zoom (decision 0043): Wide until another is picked.
enum FolderExportSettings {
    static let formatKey = "lastFolderExportFormat"
    static let defaultFormat: FolderExportFormat = .original
    static let zoomKey = "lastFolderExportZoom"
    /// Wide kept the play in frame in clearly more sampled frames than Medium (decision 0043).
    static let defaultZoom: FramingPreset = .wide

    static func lastZoom(defaults: UserDefaults = .standard) -> FramingPreset {
        defaults.string(forKey: zoomKey).flatMap(FramingPreset.init(rawValue:)) ?? defaultZoom
    }

    static func rememberZoom(_ zoom: FramingPreset, defaults: UserDefaults = .standard) {
        defaults.set(zoom.rawValue, forKey: zoomKey)
    }

    static func lastFormat(defaults: UserDefaults = .standard) -> FolderExportFormat {
        defaults.string(forKey: formatKey).flatMap(FolderExportFormat.init(rawValue:)) ?? defaultFormat
    }

    static func rememberFormat(_ format: FolderExportFormat, defaults: UserDefaults = .standard) {
        defaults.set(format.rawValue, forKey: formatKey)
    }
}

/// Exporting clips to the Mac's export folder (decisions 0041 and 0042): one clip, the selected clips, or
/// all of a game's, as Original, Vertical or both. Each goes through the phone's plan (the game label, the
/// SnagPlay mark, the end card and Export quality, decisions 0021 and 0037) and `ClipExtractor`, one at a
/// time, then is copied into a subfolder per game under a readable name. Vertical frames each landscape
/// clip at the zoom picked for the export (Wide, Medium or Tight, decision 0043) without asking: its
/// stored aim points, or following the action as a 9:16 reel does (`AutoFollowBatch`). The temporary render is removed after the copy. Cancelled or failed, nothing this
/// export wrote is left in the folder. Views show its state.
@MainActor @Observable
final class FolderExportSession: Identifiable {
    struct Item: Equatable, Sendable {
        let clipID: UUID
        /// The clip, or its slow-mo version when that's the one showing.
        let source: URL
        let label: LabelStep.LabelText?
        /// The game's subfolder, e.g. "Eagles vs Lakers 2026-11-01".
        let folderName: String
        /// The file's name without extension, e.g. "Eagles vs Lakers - Part 2 - 12.04 to 12.19".
        let filename: String
        /// The clip's stored aim points on `source`'s timeline (decision 0028), or nil for none.
        var storedAim: [AimPath.Key]? = nil
        var playerLowerThird: PlayerLowerThird? = nil
        var playerHighlight: PlayerHighlight? = nil
    }

    enum Phase: Equatable {
        case ready
        /// Scanning the Vertical clips that have no stored aim and no saved scan; `clip` of `count`.
        case findingAction(clip: Int, count: Int, progress: Double)
        case exporting
        case finished
        /// Stopped by Cancel; everything this export wrote was removed.
        case cancelled
        case failed(String)
    }

    typealias Render = (ExportPlan, URL, @escaping @MainActor (Double) -> Void) async throws -> Void
    typealias DisplaySize = (URL) async -> CGSize?

    private static let log = Logger(subsystem: "Courtside", category: "FolderExport")

    let id = UUID()
    let items: [Item]
    let quality: LabelledExportQuality
    let watermark: Bool
    let endCardOptions: [EndCardOption]
    private(set) var endCardChoice: EndCardChoice
    private(set) var folderStatus: ExportFolder.Status
    /// Original, Vertical or Both; remembered for next time.
    private(set) var format: FolderExportFormat
    /// Vertical's zoom for every clip in the export; remembered for next time. A clip that can't zoom
    /// that far uses the closest wider zoom.
    private(set) var zoom: FramingPreset
    private(set) var phase: Phase = .ready
    /// Which file is being made, from 0 (with Both, each clip is two files).
    private(set) var current = 0
    /// The whole export, 0...1.
    private(set) var progress: Double = 0
    /// The files written, in order. Emptied again if the export is cancelled or fails.
    private(set) var exported: [URL] = []
    /// Vertical clips whose action couldn't be found, so they were centered (their file names).
    private(set) var centered: [String] = []

    @ObservationIgnored private let folder: ExportFolder
    @ObservationIgnored private let freeSpace: (URL) -> Int64?
    @ObservationIgnored private let render: Render
    @ObservationIgnored private let rememberEndCard: ((EndCardChoice) -> Void)?
    @ObservationIgnored private let rememberFormat: ((FolderExportFormat) -> Void)?
    @ObservationIgnored private let rememberZoom: ((FramingPreset) -> Void)?
    @ObservationIgnored private let scan: AutoFollowBatch.Scan
    @ObservationIgnored private let displaySize: DisplaySize
    @ObservationIgnored private var task: Task<Void, Never>?

    init(
        items: [Item],
        quality: LabelledExportQuality = LabelSettings.labelledQuality,
        watermark: Bool = false,
        endCardOptions: [EndCardOption] = [],
        endCardChoice: EndCardChoice = .none,
        rememberEndCard: ((EndCardChoice) -> Void)? = nil,
        format: FolderExportFormat = FolderExportSettings.defaultFormat,
        rememberFormat: ((FolderExportFormat) -> Void)? = nil,
        zoom: FramingPreset = FolderExportSettings.defaultZoom,
        rememberZoom: ((FramingPreset) -> Void)? = nil,
        folder: ExportFolder = ExportFolder(),
        freeSpace: @escaping (URL) -> Int64? = ExportFolder.availableCapacity(at:),
        render: @escaping Render = { try await ClipExtractor.exportForSharing($0, to: $1, progress: $2) },
        scan: @escaping AutoFollowBatch.Scan = { try await MotionScanQueue.shared.scan($0, progress: $1) },
        displaySize: @escaping DisplaySize = { try? await SlowMoComposer.displaySize(of: $0) }
    ) {
        self.items = items
        self.quality = quality
        self.watermark = watermark
        self.endCardOptions = endCardOptions
        self.endCardChoice = EndCardOption.resolve(endCardChoice, in: endCardOptions).choice
        self.rememberEndCard = rememberEndCard
        self.format = format
        self.rememberFormat = rememberFormat
        self.zoom = zoom
        self.rememberZoom = rememberZoom
        self.folder = folder
        self.freeSpace = freeSpace
        self.render = render
        self.scan = scan
        self.displaySize = displaySize
        folderStatus = folder.status()
    }

    /// With today's settings: the label, mark, Export quality, and the end card, format and zoom last picked.
    /// `source` is the file to export for a single clip showing its slow-mo version.
    convenience init(clips: [Clip], source: URL? = nil, context: ModelContext) {
        self.init(
            items: clips.map { Self.item(for: $0, source: clips.count == 1 ? source : nil) },
            watermark: BrandingSettings.showsWatermark(),
            endCardOptions: EndCardOption.all(organizers: Organizer.all(in: context)),
            endCardChoice: BrandingSettings.lastEndCard(),
            rememberEndCard: { BrandingSettings.rememberEndCard($0) },
            format: FolderExportSettings.lastFormat(),
            rememberFormat: { FolderExportSettings.rememberFormat($0) },
            zoom: FolderExportSettings.lastZoom(),
            rememberZoom: { FolderExportSettings.rememberZoom($0) }
        )
    }

    static func item(for clip: Clip, source: URL? = nil) -> Item {
        let game = clip.game
        let title = game?.displayTitle ?? Game.untitled
        let source = source ?? clip.fileURL
        let isSlowMo = source == clip.slowMoURL
        return Item(
            clipID: clip.id,
            source: source,
            label: .forExport(game: game),
            folderName: ExportFolder.gameFolderName(title: title, date: game?.recordedAt ?? clip.createdAt),
            filename: ExportFolder.clipName(
                gameTitle: title,
                partTitle: game?.hasSeveralParts == true ? clip.resolvedPart?.title : nil,
                start: clip.startSeconds, end: clip.endSeconds,
                slowMo: isSlowMo
            ),
            storedAim: clip.aimTrack?.fileKeys(on: AimTimeline(clipStart: clip.startSeconds, slowMo: isSlowMo ? clip.slowMo : nil)),
            playerLowerThird: .forExport(player: clip.player),
            playerHighlight: clip.exportHighlight(slowMo: isSlowMo)
        )
    }

    // MARK: Choices

    var endCard: EndCard? { EndCardOption.resolve(endCardChoice, in: endCardOptions).card }

    func chooseEndCard(_ choice: EndCardChoice) {
        guard !isBusy else { return }
        endCardChoice = EndCardOption.resolve(choice, in: endCardOptions).choice
        rememberEndCard?(endCardChoice)
    }

    func chooseFormat(_ format: FolderExportFormat) {
        guard !isBusy, format != self.format else { return }
        self.format = format
        rememberFormat?(format)
    }

    func chooseZoom(_ zoom: FramingPreset) {
        guard !isBusy, zoom != self.zoom else { return }
        self.zoom = zoom
        rememberZoom?(zoom)
    }

    /// Whether the export makes any Vertical file, so the zoom matters.
    var makesVertical: Bool { format.formats.contains(.vertical) }

    /// How many files the export makes: one per clip, two each for Both.
    var fileCount: Int { items.count * format.formats.count }

    /// What every file adds, for the sheet's wording: "label", "mark", "end card".
    var additions: [String] {
        (items.contains { $0.label != nil } ? ["label"] : [])
            + (items.contains { $0.playerLowerThird != nil } ? ["player banner"] : []) + (watermark ? ["mark"] : []) + (endCard != nil ? ["end card"] : [])
    }

    /// The folder picked in the folder picker.
    func chooseFolder(_ url: URL) {
        do {
            try folder.choose(url)
        } catch {
            Self.log.error("Couldn't keep the export folder: \(error.localizedDescription, privacy: .public)")
        }
        folderStatus = folder.status()
    }

    // MARK: Export

    var isBusy: Bool {
        switch phase {
        case .findingAction, .exporting: true
        default: false
        }
    }
    var canStart: Bool {
        guard case .ready = folderStatus else { return false }
        return !items.isEmpty && !isBusy
    }

    /// The subfolder holding the files, for Show in Finder; the export folder when they're spread out.
    var revealFolder: URL? {
        guard let first = exported.first else { return nil }
        let folders = Set(exported.map { $0.deletingLastPathComponent() })
        return folders.count == 1 ? first.deletingLastPathComponent() : first.deletingLastPathComponent().deletingLastPathComponent()
    }

    /// The phone's plan for `item` in `format`. `framed` is a landscape clip's Vertical zoom and aim;
    /// nil fits the clip (a portrait clip, as on the phone).
    func plan(for item: Item, format: ExportFormat = .original, framed: Framed? = nil) -> ExportPlan {
        ExportPlan(source: item.source, format: format, label: item.label, quality: quality,
                   framing: framed?.framing, aim: framed?.aim, watermark: watermark, endCard: endCard, playerLowerThird: item.playerLowerThird, playerHighlight: item.playerHighlight)
    }

    typealias Framed = (framing: VerticalFraming, aim: AimPath?)

    /// The cached copy a plan may reuse: the format, framing and aim are part of it, so an Original
    /// and a Vertical of the same clip never stand in for each other.
    func cacheKey(for item: Item, plan: ExportPlan) -> LabelledExportCache.Key {
        LabelledExportCache.Key(clipID: item.clipID, source: .init(item.source), format: plan.format, label: item.label,
                                quality: quality, framing: plan.verticalFraming, aim: plan.aimPath,
                                watermark: watermark, endCard: endCard, playerLowerThird: item.playerLowerThird, playerHighlight: item.playerHighlight)
    }

    func start() {
        guard !isBusy else { return }
        folderStatus = folder.status()
        guard canStart else { return }
        exported = []
        centered = []
        progress = 0
        current = 0
        phase = .exporting
        task = Task { await run() }
    }

    /// Stops after removing whatever this export has written so far.
    func cancel() {
        task?.cancel()
    }

    /// Waits for the export (tests).
    func finish() async {
        await task?.value
    }

    private func run() async {
        guard case .ready(let root) = folder.status() else {
            folderStatus = folder.status()
            phase = .failed(FolderExportError.folderUnavailable.localizedDescription)
            return
        }
        var createdFolders: [URL] = []
        let started = root.startAccessingSecurityScopedResource()
        defer { if started { root.stopAccessingSecurityScopedResource() } }
        let formats = format.formats
        do {
            // Every file counts: Both needs room for two of each clip.
            let sources = items.flatMap { item in formats.map { _ in item.source } }
            try ExportFolder.checkSpace(needed: ExportFolder.estimatedSize(of: sources), in: root, freeSpace: freeSpace)
            let framings = formats.contains(.vertical) ? try await verticalFramings() : items.map { _ in nil }
            phase = .exporting
            for (index, item) in items.enumerated() {
                let subfolder = root.appending(path: item.folderName, directoryHint: .isDirectory)
                for (offset, format) in formats.enumerated() {
                    try Task.checkCancellation()
                    current = index * formats.count + offset
                    if !StorageManager.fileExists(at: subfolder), !createdFolders.contains(subfolder) { createdFolders.append(subfolder) }
                    let placed = try await export(item, format: format, framed: format == .vertical ? framings[index] : nil, into: subfolder)
                    exported.append(placed)
                }
            }
            progress = 1
            phase = .finished
        } catch {
            ExportFolder.removeWritten(exported, createdFolders: createdFolders)
            exported = []
            if error is CancellationError {
                phase = .cancelled
            } else {
                Self.log.error("Folder export failed: \(error.localizedDescription, privacy: .public)")
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Each item's Vertical zoom (the export's, or the closest wider one the clip allows) and aim, in
    /// order; nil for a clip that is fitted (portrait). Stored aim points are used as they are; the other landscape clips follow the action (decision 0033),
    /// scanned first when they have no saved scan, and centered when the scan fails.
    private func verticalFramings() async throws -> [Framed?] {
        var sizes: [CGSize?] = []
        for item in items {
            let size = await displaySize(item.source)
            sizes.append(size.flatMap { VerticalFraming.applies(to: $0) ? $0 : nil })
        }
        let following = items.indices.filter { sizes[$0] != nil && items[$0].storedAim == nil }
        let found = try await AutoFollowBatch.samples(
            for: following.map { AutoFollowBatch.Clip(clipID: items[$0].clipID, source: items[$0].source) }, scan: scan
        ) { [weak self] clip, count, progress in
            self?.phase = .findingAction(clip: clip, count: count, progress: progress)
        }
        var samples: [Int: [MotionSample]?] = [:]
        for (index, result) in zip(following, found) { samples[index] = result }
        return items.indices.map { index -> Framed? in
            guard let size = sizes[index] else { return nil }
            if let keys = items[index].storedAim { return AutoFollowBatch.stored(keys, videoSize: size, preset: zoom) }
            let result = samples[index] ?? nil
            if result == nil { centered.append(items[index].filename) }
            return AutoFollowBatch.following(result, videoSize: size, preset: zoom)
        }
    }

    /// One file: its rendered copy (or the clip itself when nothing is drawn on an Original, or the
    /// copy already cached), copied into the folder. The render this export made is removed either way.
    private func export(_ item: Item, format: ExportFormat, framed: Framed?, into subfolder: URL) async throws -> URL {
        let plan = plan(for: item, format: format, framed: framed)
        let name = ExportFolder.fileName(item.filename, format: format)
        let step = current, count = Double(fileCount)
        if plan.isUnchangedSource {
            progress = Double(step + 1) / count
            return try ExportFolder.place(item.source, named: name, in: subfolder)
        }
        if let cached = LabelledExportCache.shared.file(for: cacheKey(for: item, plan: plan)) {
            progress = Double(step + 1) / count
            return try ExportFolder.place(cached, named: name, in: subfolder)
        }
        let temporary = StorageManager.makeExportURL(clipID: item.clipID, format: format)
        defer { StorageManager.removeExport(at: temporary) }
        try await render(plan, temporary) { [weak self] value in
            self?.progress = (Double(step) + value) / count
        }
        try Task.checkCancellation()
        return try ExportFolder.place(temporary, named: name, in: subfolder)
    }
}
