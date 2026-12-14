import Foundation
import OSLog
import SwiftData

/// Exporting clips to the Mac's export folder (decision 0041): one clip, the selected clips, or all of a
/// game's. Each goes through the phone's Share plan (Original, with the game label, the SnagPlay mark,
/// the end card and Export quality, decisions 0021 and 0037) and `ClipExtractor`, one at a time, then is
/// copied into a subfolder per game under a readable name. The temporary render is removed after the
/// copy. Cancelled or failed, nothing this export wrote is left in the folder. Views show its state.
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
    }

    enum Phase: Equatable {
        case ready
        case exporting
        case finished
        /// Stopped by Cancel; everything this export wrote was removed.
        case cancelled
        case failed(String)
    }

    typealias Render = (ExportPlan, URL, @escaping @MainActor (Double) -> Void) async throws -> Void

    private static let log = Logger(subsystem: "Courtside", category: "FolderExport")

    let id = UUID()
    let items: [Item]
    let quality: LabelledExportQuality
    let watermark: Bool
    let endCardOptions: [EndCardOption]
    private(set) var endCardChoice: EndCardChoice
    private(set) var folderStatus: ExportFolder.Status
    private(set) var phase: Phase = .ready
    /// Which clip is being made, from 0.
    private(set) var current = 0
    /// The whole export, 0...1.
    private(set) var progress: Double = 0
    /// The files written, in order. Emptied again if the export is cancelled or fails.
    private(set) var exported: [URL] = []

    @ObservationIgnored private let folder: ExportFolder
    @ObservationIgnored private let freeSpace: (URL) -> Int64?
    @ObservationIgnored private let render: Render
    @ObservationIgnored private let rememberEndCard: ((EndCardChoice) -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(
        items: [Item],
        quality: LabelledExportQuality = LabelSettings.labelledQuality,
        watermark: Bool = false,
        endCardOptions: [EndCardOption] = [],
        endCardChoice: EndCardChoice = .none,
        rememberEndCard: ((EndCardChoice) -> Void)? = nil,
        folder: ExportFolder = ExportFolder(),
        freeSpace: @escaping (URL) -> Int64? = ExportFolder.availableCapacity(at:),
        render: @escaping Render = { try await ClipExtractor.exportForSharing($0, to: $1, progress: $2) }
    ) {
        self.items = items
        self.quality = quality
        self.watermark = watermark
        self.endCardOptions = endCardOptions
        self.endCardChoice = EndCardOption.resolve(endCardChoice, in: endCardOptions).choice
        self.rememberEndCard = rememberEndCard
        self.folder = folder
        self.freeSpace = freeSpace
        self.render = render
        folderStatus = folder.status()
    }

    /// With today's settings: the label, mark, Export quality and the end card last picked.
    /// `source` is the file to export for a single clip showing its slow-mo version.
    convenience init(clips: [Clip], source: URL? = nil, context: ModelContext) {
        self.init(
            items: clips.map { Self.item(for: $0, source: clips.count == 1 ? source : nil) },
            watermark: BrandingSettings.showsWatermark(),
            endCardOptions: EndCardOption.all(organizers: Organizer.all(in: context)),
            endCardChoice: BrandingSettings.lastEndCard(),
            rememberEndCard: { BrandingSettings.rememberEndCard($0) }
        )
    }

    static func item(for clip: Clip, source: URL? = nil) -> Item {
        let game = clip.game
        let title = game?.displayTitle ?? Game.untitled
        let source = source ?? clip.fileURL
        return Item(
            clipID: clip.id,
            source: source,
            label: .forExport(game: game),
            folderName: ExportFolder.gameFolderName(title: title, date: game?.recordedAt ?? clip.createdAt),
            filename: ExportFolder.clipName(
                gameTitle: title,
                partTitle: game?.hasSeveralParts == true ? clip.resolvedPart?.title : nil,
                start: clip.startSeconds, end: clip.endSeconds,
                slowMo: source == clip.slowMoURL
            )
        )
    }

    // MARK: Choices

    var endCard: EndCard? { EndCardOption.resolve(endCardChoice, in: endCardOptions).card }

    func chooseEndCard(_ choice: EndCardChoice) {
        guard !isBusy else { return }
        endCardChoice = EndCardOption.resolve(choice, in: endCardOptions).choice
        rememberEndCard?(endCardChoice)
    }

    /// What every file adds, for the sheet's wording: "label", "mark", "end card".
    var additions: [String] {
        (items.contains { $0.label != nil } ? ["label"] : []) + (watermark ? ["mark"] : []) + (endCard != nil ? ["end card"] : [])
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

    var isBusy: Bool { phase == .exporting }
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

    func plan(for item: Item) -> ExportPlan {
        ExportPlan(source: item.source, format: .original, label: item.label, quality: quality, watermark: watermark, endCard: endCard)
    }

    func start() {
        guard !isBusy else { return }
        folderStatus = folder.status()
        guard canStart else { return }
        exported = []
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
        do {
            try ExportFolder.checkSpace(needed: ExportFolder.estimatedSize(of: items.map(\.source)), in: root, freeSpace: freeSpace)
            for (index, item) in items.enumerated() {
                try Task.checkCancellation()
                current = index
                let subfolder = root.appending(path: item.folderName, directoryHint: .isDirectory)
                if !StorageManager.fileExists(at: subfolder) { createdFolders.append(subfolder) }
                let placed = try await export(item, index: index, into: subfolder)
                exported.append(placed)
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

    /// One clip: its rendered copy (or the clip itself when nothing is drawn on it, or the copy
    /// already cached), copied into the folder. The render this export made is removed either way.
    private func export(_ item: Item, index: Int, into subfolder: URL) async throws -> URL {
        let plan = plan(for: item)
        let count = Double(items.count)
        if plan.isUnchangedSource {
            progress = Double(index + 1) / count
            return try ExportFolder.place(item.source, named: item.filename, in: subfolder)
        }
        let key = LabelledExportCache.Key(clipID: item.clipID, source: .init(item.source), format: .original, label: item.label,
                                          quality: quality, watermark: watermark, endCard: endCard)
        if let cached = LabelledExportCache.shared.file(for: key) {
            progress = Double(index + 1) / count
            return try ExportFolder.place(cached, named: item.filename, in: subfolder)
        }
        let temporary = StorageManager.makeExportURL(clipID: item.clipID, format: .original)
        defer { StorageManager.removeExport(at: temporary) }
        try await render(plan, temporary) { [weak self] value in
            self?.progress = (Double(index) + value) / count
        }
        try Task.checkCancellation()
        return try ExportFolder.place(temporary, named: item.filename, in: subfolder)
    }
}
