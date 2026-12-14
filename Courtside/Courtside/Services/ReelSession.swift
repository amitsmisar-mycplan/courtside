import Foundation
import OSLog
import SwiftData

/// A clip as a reel holds it (decision 0038): what the reel needs, copied when it's picked. Reels
/// aren't stored and don't point at `Clip` records, so deleting a clip never touches a reel; a clip
/// whose file is gone by export time is skipped, with a notice.
struct ReelItem: Identifiable, Hashable, Sendable {
    let clipID: UUID
    let gameID: UUID
    let gameTitle: String
    let gameDate: Date
    let tournament: String?
    let partIndex: Int
    /// "Part 2" for a game with several videos (as in the picker), else nil.
    let partTitle: String?
    /// Where the clip starts in its part's video, for the default order.
    let startSeconds: Double
    let clipFilename: String
    let duration: Double
    let slowMoFilename: String?
    /// Length of the slow-mo version.
    let slowMoDuration: Double?
    /// The game's label parts (decision 0019), or nil when the game has none.
    let label: LabelStep.LabelText?
    /// The slow-mo version instead of the clip.
    var usesSlowMo = false

    var id: UUID { clipID }
    var hasSlowMo: Bool { slowMoFilename != nil }
    var length: Double { usesSlowMo ? slowMoDuration ?? duration : duration }
    var source: URL { StorageManager.clipURL(filename: usesSlowMo ? slowMoFilename ?? clipFilename : clipFilename) }
    var isOnPhone: Bool { StorageManager.fileExists(at: source) }
    /// Where in the game: "Part 2 · 0:04", or "0:04" for a game with one video.
    var position: String { [partTitle, Format.duration(startSeconds)].compactMap { $0 }.joined(separator: " · ") }
    /// For the skipped-clip notice: "Eagles vs Lakers · 12:04".
    var summary: String { "\(gameTitle) · \(position)" }

    init(
        clipID: UUID, gameID: UUID, gameTitle: String, gameDate: Date, tournament: String? = nil, partIndex: Int = 0, partTitle: String? = nil,
        startSeconds: Double, clipFilename: String, duration: Double, slowMoFilename: String? = nil,
        slowMoDuration: Double? = nil, label: LabelStep.LabelText? = nil
    ) {
        self.clipID = clipID
        self.gameID = gameID
        self.gameTitle = gameTitle
        self.gameDate = gameDate
        self.tournament = tournament
        self.partIndex = partIndex
        self.partTitle = partTitle
        self.startSeconds = startSeconds
        self.clipFilename = clipFilename
        self.duration = duration
        self.slowMoFilename = slowMoFilename
        self.slowMoDuration = slowMoDuration
        self.label = label
    }

    @MainActor init(clip: Clip) {
        let game = clip.game
        let slowMo = clip.slowMo
        self.init(
            clipID: clip.id,
            gameID: game?.id ?? UUID(),
            gameTitle: game?.displayTitle ?? Game.untitled,
            gameDate: game?.recordedAt ?? clip.createdAt,
            tournament: game?.tournament?.nonEmpty,
            partIndex: clip.resolvedPart?.index ?? 0,
            partTitle: game?.hasSeveralParts == true ? clip.resolvedPart?.title : nil,
            startSeconds: clip.startSeconds,
            clipFilename: clip.filename,
            duration: clip.window.duration,
            slowMoFilename: slowMo == nil ? nil : clip.slowMoFilename,
            slowMoDuration: slowMo.map {
                SlowMotion.outputDuration(clipDuration: clip.window.duration, segment: $0.segment, speed: $0.speed)
            },
            // The label's own content rule (decision 0019), whatever the export-label setting: the
            // reel has its own switch.
            label: .forExport(game: game, mode: .openAndClose)
        )
    }

    /// The default order: by game date, then where in the game (part, then time).
    static func inGameOrder(_ a: ReelItem, _ b: ReelItem) -> Bool {
        if a.gameDate != b.gameDate { return a.gameDate < b.gameDate }
        if a.gameID != b.gameID { return a.gameID.uuidString < b.gameID.uuidString }
        if a.partIndex != b.partIndex { return a.partIndex < b.partIndex }
        return a.startSeconds < b.startSeconds
    }
}

/// The reel screen's remembered format, phone and Mac (decision 0041): 16:9 until 9:16 is picked.
enum ReelSettings {
    static let formatKey = "lastReelFormat"
    static let defaultFormat: ReelFormat = .wide

    static func lastFormat(defaults: UserDefaults = .standard) -> ReelFormat {
        defaults.string(forKey: formatKey).flatMap(ReelFormat.init(rawValue:)) ?? defaultFormat
    }

    static func rememberFormat(_ format: ReelFormat, defaults: UserDefaults = .standard) {
        defaults.set(format.rawValue, forKey: formatKey)
    }
}

/// Making a highlight reel from one game's clips or a tournament recap across games (decision
/// 0038): the picked clips, their order and options, the cards and sound, then the render through
/// `ClipExtractor.exportReel` and the save or share. Lives only while its screen is open; nothing
/// is stored. Views show its state and send intents.
@MainActor @Observable
final class ReelSession: Identifiable {
    enum Kind: Equatable {
        /// Clips from one game.
        case game
        /// Clips from several games.
        case recap
    }

    enum Sound: String, CaseIterable, Identifiable {
        case none
        case clipAudio
        case music

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: "None"
            case .clipAudio: "Clip audio only"
            case .music: "Add music from Files"
            }
        }
    }

    enum Phase: Equatable {
        case editing
        /// Scanning a 9:16 reel's clips for auto-follow; `clip` of `count` are the clips without a saved scan.
        case findingAction(clip: Int, count: Int, progress: Double)
        case exporting
        case saving
        case sharing
        case saved
        /// Written to the Mac's export folder (decision 0041), as this file.
        case exported(URL)
        /// Photos access is off; only Settings can turn it back on.
        case denied
        case failed(String)
    }

    enum Destination {
        case photos
        case share
        /// The Mac's export folder (decision 0041).
        case folder
    }

    /// A soft limit, past which the screen suggests trimming; never enforced.
    static let gameLengthWarning: Double = 60
    static let recapLengthWarning: Double = 180
    /// A recap's opening title when its games don't share a tournament.
    static let recapTitle = "Highlights"

    typealias Scan = @Sendable (URL, @escaping @Sendable (Double) -> Void) async throws -> [MotionSample]

    private static let log = Logger(subsystem: "Courtside", category: "Reel")

    let id = UUID()
    let kind: Kind
    private(set) var items: [ReelItem]
    /// The opening title; nothing is drawn when it's empty or `showsTitle` is off.
    var title: String
    var showsTitle = true
    /// 16:9 unless the last reel was made 9:16: organizers' court footage is landscape (decision 0041).
    var format: ReelFormat {
        didSet { rememberFormat?(format) }
    }
    /// Each clip's game label as a caption: on for recaps (it says which game), off for one game.
    var showsLabels: Bool
    /// The SnagPlay mark (decision 0037), as the setting says.
    let watermark: Bool
    let quality: LabelledExportQuality
    /// None, SnagPlay, then each organizer; the pick also styles the opening title.
    let endCardOptions: [EndCardOption]
    private(set) var endCardChoice: EndCardChoice
    private(set) var sound: Sound = .clipAudio
    /// The app's copy of the picked song, relative to `StorageManager.reelMusicDirectory`.
    private(set) var musicFilename: String?
    /// The song's name as picked, for the screen.
    private(set) var musicName: String?
    private(set) var phase: Phase = .editing
    private(set) var progress: Double = 0
    /// When the current render started, for the elapsed time on screen.
    private(set) var renderStartedAt: Date?
    /// Clips left out of the last export because their file was gone.
    private(set) var skipped: [String] = []

    @ObservationIgnored private let photos: PhotoLibrarySaving
    @ObservationIgnored private let sharer: FileSharing
    @ObservationIgnored private let scan: Scan
    @ObservationIgnored private let rememberEndCard: ((EndCardChoice) -> Void)?
    @ObservationIgnored private let rememberFormat: ((ReelFormat) -> Void)?
    @ObservationIgnored private let folder: ExportFolder
    @ObservationIgnored private let freeSpace: (URL) -> Int64?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(
        kind: Kind,
        items: [ReelItem],
        watermark: Bool = false,
        quality: LabelledExportQuality = .hd1080,
        endCardOptions: [EndCardOption] = [.none, .snagPlay],
        endCardChoice: EndCardChoice = .none,
        rememberEndCard: ((EndCardChoice) -> Void)? = nil,
        format: ReelFormat = ReelSettings.defaultFormat,
        rememberFormat: ((ReelFormat) -> Void)? = nil,
        photos: PhotoLibrarySaving = PhotoLibraryService(),
        sharer: FileSharing = SystemFileSharing(),
        folder: ExportFolder = ExportFolder(),
        freeSpace: @escaping (URL) -> Int64? = ExportFolder.availableCapacity(at:),
        scan: @escaping Scan = { try await MotionScanQueue.shared.scan($0, progress: $1) }
    ) {
        self.kind = kind
        self.items = items.sorted(by: ReelItem.inGameOrder)
        self.watermark = watermark
        self.quality = quality
        self.endCardOptions = endCardOptions
        self.endCardChoice = EndCardOption.resolve(endCardChoice, in: endCardOptions).choice
        self.rememberEndCard = rememberEndCard
        self.format = format
        self.rememberFormat = rememberFormat
        self.photos = photos
        self.sharer = sharer
        self.folder = folder
        self.freeSpace = freeSpace
        self.scan = scan
        showsLabels = kind == .recap
        title = Self.defaultTitle(kind: kind, items: items)
    }

    /// With today's settings: the mark, Export quality, organizers and the end card last picked.
    convenience init(kind: Kind, clips: [Clip], context: ModelContext) {
        self.init(
            kind: kind,
            items: clips.map(ReelItem.init(clip:)),
            watermark: BrandingSettings.showsWatermark(),
            quality: LabelSettings.labelledQuality,
            endCardOptions: EndCardOption.all(organizers: Organizer.all(in: context)),
            endCardChoice: BrandingSettings.lastEndCard(),
            rememberEndCard: { BrandingSettings.rememberEndCard($0) },
            format: ReelSettings.lastFormat(),
            rememberFormat: { ReelSettings.rememberFormat($0) }
        )
    }

    /// One game: its title. A recap: the tournament its games share, else "Highlights".
    static func defaultTitle(kind: Kind, items: [ReelItem]) -> String {
        switch kind {
        case .game:
            return items.first?.gameTitle ?? ""
        case .recap:
            let tournaments = Set(items.map { $0.tournament ?? "" })
            if tournaments.count == 1, let only = tournaments.first, !only.isEmpty { return only }
            return recapTitle
        }
    }

    // MARK: Clips

    /// Drag to reorder.
    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard !isBusy else { return }
        items.move(fromOffsets: source, toOffset: destination)
    }

    func remove(atOffsets offsets: IndexSet) {
        guard !isBusy else { return }
        items.remove(atOffsets: offsets)
    }

    func remove(_ id: UUID) {
        guard !isBusy else { return }
        items.removeAll { $0.id == id }
    }

    func setSlowMo(_ on: Bool, for id: UUID) {
        guard !isBusy, let index = items.firstIndex(where: { $0.id == id }), items[index].hasSlowMo else { return }
        items[index].usesSlowMo = on
    }

    /// The picker's new selection: clips kept stay where they were, with their options; clips no
    /// longer picked go; new ones follow in game order.
    func setPicked(_ picked: [ReelItem]) {
        guard !isBusy else { return }
        let ids = Set(picked.map(\.id))
        let kept = items.filter { ids.contains($0.id) }
        let keptIDs = Set(kept.map(\.id))
        items = kept + picked.filter { !keptIDs.contains($0.id) }.sorted(by: ReelItem.inGameOrder)
    }

    // MARK: Cards (decisions 0037 and 0038)

    /// The closing card; nil for None.
    var endCard: EndCard? { EndCardOption.resolve(endCardChoice, in: endCardOptions).card }

    func chooseEndCard(_ choice: EndCardChoice) {
        guard !isBusy else { return }
        endCardChoice = EndCardOption.resolve(choice, in: endCardOptions).choice
        rememberEndCard?(endCardChoice)
    }

    /// The opening title, drawn like an organizer's card: with an organizer picked as the end card,
    /// on their color with their logo and name under the title; otherwise on SnagPlay's dark color.
    var openingCard: EndCard? {
        guard showsTitle, let title = title.nonEmpty else { return nil }
        if case .organizer(var card)? = endCard {
            let organizer = card.name
            card.name = title
            card.tagline = organizer == title ? nil : organizer
            card.website = nil
            card.showsMadeWith = false
            return .organizer(card)
        }
        return .organizer(EndCard.OrganizerCard(name: title, accent: BrandingCopy.snagPlayBackground, showsMadeWith: false))
    }

    // MARK: Sound

    /// None or Clip audio only. Leaving music removes the copied song.
    func setSound(_ sound: Sound) {
        guard !isBusy, sound != .music else { return }
        removeMusic()
        self.sound = sound
    }

    /// A song picked in Files: copied into the app, replacing any earlier pick.
    func importMusic(from url: URL) {
        guard !isBusy else { return }
        do {
            let filename = try StorageManager.saveReelMusic(fromFile: url)
            removeMusic()
            musicFilename = filename
            musicName = url.deletingPathExtension().lastPathComponent
            sound = .music
        } catch {
            Self.log.error("Couldn't copy the music: \(error.localizedDescription, privacy: .public)")
            phase = .failed(ReelError.musicUnreadable.localizedDescription)
        }
    }

    private func removeMusic() {
        if let musicFilename { StorageManager.removeReelMusic(filename: musicFilename) }
        musicFilename = nil
        musicName = nil
        if sound == .music { sound = .clipAudio }
    }

    // MARK: Length

    /// Every clip plus the cards.
    var totalLength: Double {
        items.reduce(0) { $0 + $1.length }
            + (openingCard != nil ? EndCard.duration : 0) + (endCard != nil ? EndCard.duration : 0)
    }

    var lengthWarningLimit: Double { kind == .game ? Self.gameLengthWarning : Self.recapLengthWarning }

    /// Past the soft limit: the screen suggests trimming, but never blocks.
    var isLong: Bool { totalLength > lengthWarningLimit }

    // MARK: Export

    var isBusy: Bool {
        switch phase {
        case .findingAction, .exporting, .saving, .sharing: true
        default: false
        }
    }

    var canExport: Bool { !items.isEmpty && !isBusy }

    func save() { start(.photos) }
    func share() { start(.share) }
    /// Mac: into the export folder (decision 0041).
    func exportToFolder() {
        folderStatus = folder.status()
        guard case .ready = folderStatus else { return }
        start(.folder)
    }

    /// The export folder, or why it must be picked first (Mac).
    private(set) var folderStatus: ExportFolder.Status?

    func refreshFolder() {
        folderStatus = folder.status()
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

    /// The reel's file in the folder: in the game's subfolder for one game, at the top for a recap.
    func folderPlacement(in root: URL) -> (folder: URL, name: String) {
        let name = ExportFolder.reelName(title: showsTitle ? title : "", fallback: kind == .recap ? "Recap" : "Reel")
        guard kind == .game, let first = items.first else { return (root, name) }
        return (root.appending(path: ExportFolder.gameFolderName(title: first.gameTitle, date: first.gameDate), directoryHint: .isDirectory), name)
    }

    /// Stops the scan or render; the partial file is removed and nothing is saved.
    func cancel() {
        task?.cancel()
    }

    /// The screen closed, done or cancelled: stops any render and removes the copied song.
    func close() {
        cancel()
        removeMusic()
    }

    /// Back to the reel after a save, a failure or a refusal.
    func dismissResult() {
        guard !isBusy else { return }
        phase = .editing
    }

    /// Waits for the current export (tests).
    func finish() async {
        await task?.value
    }

    private func start(_ destination: Destination) {
        guard canExport else { return }
        progress = 0
        skipped = []
        task = Task { await run(destination) }
    }

    private func run(_ destination: Destination) async {
        // Ask before rendering, so a refusal doesn't cost the parent a wait.
        if destination == .photos, await photos.requestAddAccess() != .granted {
            phase = .denied
            return
        }
        let present = items.filter(\.isOnPhone)
        skipped = items.filter { !$0.isOnPhone }.map(\.summary)
        guard !present.isEmpty else {
            phase = .failed(ReelError.noClips.localizedDescription)
            return
        }
        // The folder: there, and with room, before any scan or render.
        var root: URL?
        if destination == .folder {
            guard case .ready(let url) = folder.status() else {
                phase = .failed(FolderExportError.folderUnavailable.localizedDescription)
                return
            }
            do {
                try ExportFolder.withAccess(to: url) {
                    try ExportFolder.checkSpace(needed: ExportFolder.estimatedSize(of: present.map(\.source)), in: url, freeSpace: freeSpace)
                }
            } catch {
                phase = .failed(error.localizedDescription)
                return
            }
            root = url
        }
        let plan: ReelPlan
        do {
            plan = try await self.plan(for: present)
        } catch is CancellationError {
            phase = .editing
            return
        } catch {
            phase = .failed(error.localizedDescription)
            return
        }

        phase = .exporting
        renderStartedAt = .now
        let destinationURL = StorageManager.makeReelExportURL()
        do {
            try await ClipExtractor.exportReel(plan, to: destinationURL) { [weak self] value in
                self?.progress = value
            }
        } catch is CancellationError {
            StorageManager.removeExport(at: destinationURL)
            phase = .editing
            return
        } catch {
            StorageManager.removeExport(at: destinationURL)
            Self.log.error("Reel export failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed(error.localizedDescription)
            return
        }
        switch destination {
        case .photos:
            phase = .saving
            do {
                try await photos.saveVideo(at: destinationURL)
                phase = .saved
            } catch {
                phase = .failed(error.localizedDescription)
            }
        case .share:
            phase = .sharing
            await sharer.share(destinationURL)
            phase = .editing
        case .folder:
            phase = .saving
            if let root {
                let placement = folderPlacement(in: root)
                do {
                    let file = try ExportFolder.withAccess(to: root) {
                        try ExportFolder.place(destinationURL, named: placement.name, in: placement.folder)
                    }
                    phase = .exported(file)
                } catch {
                    Self.log.error("Couldn't copy the reel to the export folder: \(error.localizedDescription, privacy: .public)")
                    phase = .failed(error.localizedDescription)
                }
            }
        }
        StorageManager.removeExport(at: destinationURL)
    }

    /// The plan for the clips still on the phone. For 9:16, each landscape clip is framed at Medium
    /// and follows the action from its saved motion scan (decision 0033); a clip without one is
    /// scanned first, and the scan is saved. A scan that fails leaves that clip centered.
    func plan(for present: [ReelItem]) async throws -> ReelPlan {
        var music: URL?
        if sound == .music {
            guard let musicFilename, StorageManager.fileExists(at: StorageManager.reelMusicURL(filename: musicFilename)) else {
                throw ReelError.musicUnreadable
            }
            music = StorageManager.reelMusicURL(filename: musicFilename)
        }
        var segments = present.map { ReelSegment(source: $0.source, label: showsLabels ? $0.label : nil) }
        if format == .tall {
            try await frame(&segments, items: present)
        }
        return ReelPlan(
            segments: segments,
            format: format,
            opening: openingCard,
            endCard: endCard,
            watermark: watermark,
            sound: music.map(ReelPlan.Sound.music) ?? (sound == .none ? .none : .clipAudio),
            maxLongSide: quality == .hd1080 ? ExportPlan.cappedLongSide : nil
        )
    }

    private func frame(_ segments: inout [ReelSegment], items present: [ReelItem]) async throws {
        var landscape: [(index: Int, size: CGSize, samples: [MotionSample]?)] = []
        for (index, item) in present.enumerated() {
            guard let size = try? await SlowMoComposer.displaySize(of: item.source), VerticalFraming.applies(to: size) else { continue }
            landscape.append((index, size, StorageManager.loadMotionScan(forClipID: item.clipID, source: item.source)))
        }
        let count = landscape.filter { $0.samples == nil }.count
        var scanned = 0
        for (index, size, saved) in landscape {
            try Task.checkCancellation()
            let item = present[index]
            var samples = saved
            if samples == nil {
                scanned += 1
                let number = scanned
                phase = .findingAction(clip: number, count: count, progress: 0)
                let report: @Sendable (Double) -> Void = { [weak self] value in
                    Task { @MainActor in
                        if case .findingAction(number, count, _)? = self?.phase { self?.phase = .findingAction(clip: number, count: count, progress: value) }
                    }
                }
                do {
                    let found = try await scan(item.source, report)
                    StorageManager.saveMotionScan(found, forClipID: item.clipID, source: item.source)
                    samples = found
                } catch {
                    try Task.checkCancellation()
                    Self.log.error("Auto-follow scan failed for a reel clip: \(error.localizedDescription, privacy: .public)")
                }
            }
            let zoom = FramingPreset.medium.zoom(videoSize: size)
            var framing = VerticalFraming(zoom: zoom).clamped(videoSize: size)
            if let samples {
                let path = AimPath(keys: AutoAim.keys(from: samples, zoom: zoom, videoSize: size))
                if path.isStatic {
                    if let center = path.keys.first?.center { framing = VerticalFraming(zoom: zoom, center: center).clamped(videoSize: size) }
                } else {
                    segments[index].aimPath = path
                }
            }
            segments[index].framing = framing
        }
        try Task.checkCancellation()
    }
}
