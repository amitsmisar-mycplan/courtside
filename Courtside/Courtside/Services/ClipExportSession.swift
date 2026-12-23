import AVFoundation
import OSLog
import SwiftData
import UIKit

/// One format/framing flow for Photos and sharing, using the same ClipExtractor pipeline.
/// Sharing never asks for Photos access; its temporary vertical file lives until sharing closes.
@MainActor @Observable
final class ClipExportSession: Identifiable {
    enum Destination { case photos, share }

    enum Phase: Equatable {
        case choosing
        /// Vertical picked for a landscape clip: zoom and aim points before saving.
        case framing
        case exporting
        case saving
        case saved(ExportFormat)
        case sharing
        /// The system share sheet closed, including dismissal without sending.
        case shareClosed
        /// Photos access is off; only Settings can turn it back on.
        case denied
        case failed(String)
    }

    private static let log = Logger(subsystem: "Courtside", category: "Export")

    let id = UUID()
    let destination: Destination
    let clipID: UUID
    /// The file being exported: the clip, or its slow-mo version when that's the one showing.
    let source: URL
    private(set) var phase: Phase = .choosing
    private(set) var format: ExportFormat?
    private(set) var progress: Double = 0
    /// The source as shown (rotation applied); nil until loaded.
    private(set) var sourceSize: CGSize?
    private(set) var isLoaded = false
    /// The game label to burn in, or nil when the setting is Off or the game has no label text.
    let label: LabelStep.LabelText?
    let playerLowerThird: PlayerLowerThird?
    let playerHighlight: PlayerHighlight?
    /// Resolution of exports that draw something (decisions 0021 and 0037); no effect on plain ones.
    let quality: LabelledExportQuality
    /// The SnagPlay mark in the corner (decision 0037).
    let watermark: Bool
    /// The "End card" picker: None, SnagPlay, then each organizer.
    let endCardOptions: [EndCardOption]
    /// The card picked; None unless the parent picks one (or picked one last time).
    private(set) var endCardChoice: EndCardChoice
    /// When the current render started, for the elapsed time on screen.
    private(set) var renderStartedAt: Date?
    /// Vertical zoom for a landscape clip (decision 0024): one value for the whole export. Starts at
    /// Medium once the clip's size is known (decision 0032).
    private(set) var zoom: Double = 0
    @ObservationIgnored private var zoomSet = false
    /// Aim points on the source file's timeline, in time order (decision 0028). Always at least one;
    /// a clip without stored points starts with one, centered.
    private(set) var aimKeys: [AimPath.Key]
    /// An aim dragged between points, kept only if the parent adds it as a point.
    private(set) var draft: CGPoint?
    /// Plays the source under the window, for aiming at any moment.
    let preview = ScrubPlayer()

    /// Auto-follow (decision 0033): the points come from where the motion is.
    enum AutoFollow: Equatable {
        case off
        /// Scanning the clip, 0...1.
        case finding(Double)
        case on
        /// The scan failed; the aim is centered.
        case failed
    }

    private(set) var autoFollow: AutoFollow = .off
    /// Whether the points were made by auto-follow; a hand edit makes them manual (decision 0033).
    private(set) var aimOrigin: AimTrack.Origin
    var isAutoFollowing: Bool { aimOrigin == .automatic }
    var isFindingAction: Bool { if case .finding = autoFollow { true } else { false } }

    /// Converts stored points (game-video seconds) to the source's seconds; nil when the session
    /// isn't tied to a stored clip (then points aren't saved).
    let timeline: AimTimeline?

    @ObservationIgnored private let sharer: FileSharing
    @ObservationIgnored private let photos: PhotoLibrarySaving
    @ObservationIgnored private let rememberEndCard: ((EndCardChoice) -> Void)?
    @ObservationIgnored private let saveAim: (@MainActor (AimTrack?) -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// True while a drag has changed a stored point, so it's saved when the drag ends.
    @ObservationIgnored private var aimChanged = false
    /// Auto-follow starts by itself for a clip with no stored aim.
    @ObservationIgnored private let followsByDefault: Bool
    @ObservationIgnored private let hasStoredAim: Bool
    /// True once the parent has turned auto-follow off (or set points by hand) for this clip, so a
    /// centered aim is stored as a choice and auto-follow doesn't come back on next time.
    @ObservationIgnored private var autoDeclined: Bool
    /// Where the motion is in the source, once scanned.
    @ObservationIgnored private var motion: [MotionSample]?
    @ObservationIgnored private var autoTask: Task<Void, Never>?

    init(
        clipID: UUID,
        source: URL,
        label: LabelStep.LabelText? = nil,
        quality: LabelledExportQuality = LabelSettings.labelledQuality,
        playerLowerThird: PlayerLowerThird? = nil,
        playerHighlight: PlayerHighlight? = nil,
        aimTrack: AimTrack? = nil,
        timeline: AimTimeline? = nil,
        saveAim: (@MainActor (AimTrack?) -> Void)? = nil,
        followsByDefault: Bool = false,
        watermark: Bool = false,
        endCardOptions: [EndCardOption] = [],
        endCardChoice: EndCardChoice = .none,
        rememberEndCard: ((EndCardChoice) -> Void)? = nil,
        photos: PhotoLibrarySaving = PhotoLibraryService(),
        destination: Destination = .photos,
        sharer: FileSharing = SystemFileSharing()
    ) {
        self.destination = destination
        self.sharer = sharer
        self.clipID = clipID
        self.source = source
        self.label = label
        self.playerLowerThird = playerLowerThird
        self.playerHighlight = playerHighlight
        self.quality = quality
        self.watermark = watermark
        self.endCardOptions = endCardOptions
        self.endCardChoice = EndCardOption.resolve(endCardChoice, in: endCardOptions).choice
        self.rememberEndCard = rememberEndCard
        self.timeline = timeline
        self.saveAim = saveAim
        self.photos = photos
        let stored = timeline.flatMap { aimTrack?.fileKeys(on: $0) }
        aimKeys = stored ?? [AimPath.Key(time: 0, center: CGPoint(x: 0.5, y: 0.5))]
        aimOrigin = aimTrack?.origin ?? .manual
        // A stored centered aim is only kept when auto-follow was turned off for the clip.
        autoDeclined = aimTrack.map { $0.origin == .manual && $0.points.count == 1 } ?? false
        hasStoredAim = aimTrack != nil
        self.followsByDefault = followsByDefault
    }

    /// Loads stored aim points; Photos persists edits, sharing keeps them session-local.
    /// `source` is the clip or its slow-mo version, whichever is showing.
    convenience init(clip: Clip, source: URL, context: ModelContext, destination: Destination = .photos) {
        let isSlowMo = clip.slowMoURL == source
        self.init(
            clipID: clip.id,
            source: source,
            label: .forExport(game: clip.game),
            playerLowerThird: .forExport(player: clip.player),
            playerHighlight: clip.exportHighlight(slowMo: isSlowMo),
            aimTrack: clip.aimTrack,
            timeline: AimTimeline(clipStart: clip.startSeconds, slowMo: isSlowMo ? clip.slowMo : nil),
            saveAim: { track in
                guard destination == .photos else { return }
                clip.aimTrack = track
                try? context.save()
            },
            followsByDefault: AutoFollowSettings.isOnByDefault,
            watermark: BrandingSettings.showsWatermark(),
            endCardOptions: EndCardOption.all(organizers: Organizer.all(in: context)),
            endCardChoice: BrandingSettings.lastEndCard(),
            rememberEndCard: { BrandingSettings.rememberEndCard($0) },
            destination: destination
        )
    }

    func plan(for format: ExportFormat) -> ExportPlan {
        ExportPlan(source: source, format: format, label: label, quality: quality,
                   framing: framing(for: format), aim: format == .vertical && canFrame ? AimPath(keys: aimKeys) : nil,
                   watermark: watermark, endCard: endCard, playerLowerThird: playerLowerThird, playerHighlight: playerHighlight)
    }

    /// The cached-copy key for `plan`, or nil when nothing is drawn (nothing is cached then).
    private func cacheKey(for plan: ExportPlan) -> LabelledExportCache.Key? {
        guard playerHighlight != nil || playerLowerThird != nil || label != nil || watermark || endCard != nil else { return nil }
        return LabelledExportCache.Key(clipID: clipID, source: .init(source), format: plan.format, label: label, quality: quality,
                                       framing: plan.verticalFraming, aim: plan.aimPath, watermark: watermark, endCard: endCard, playerLowerThird: playerLowerThird, playerHighlight: playerHighlight)
    }

    // MARK: End card (decision 0037)

    /// The card the picked option draws; nil for None.
    var endCard: EndCard? { EndCardOption.resolve(endCardChoice, in: endCardOptions).card }

    /// Picking in the "End card" menu; remembered for next time.
    func chooseEndCard(_ choice: EndCardChoice) {
        guard !isBusy else { return }
        endCardChoice = EndCardOption.resolve(choice, in: endCardOptions).choice
        rememberEndCard?(endCardChoice)
    }

    /// What a render adds, for the sheet's wording: "label", "mark", "end card".
    var additions: [String] {
        (playerHighlight != nil ? ["player highlight"] : []) + (label != nil ? ["label"] : []) + (playerLowerThird != nil ? ["player banner"] : []) + (watermark ? ["mark"] : []) + (endCard != nil ? ["end card"] : [])
    }

    /// The framing a Vertical export of this clip uses; nil for Original and portrait clips.
    private func framing(for format: ExportFormat) -> VerticalFraming? {
        guard format == .vertical, canFrame, let sourceSize else { return nil }
        return VerticalFraming(zoom: zoom, center: aimKeys[0].center).clamped(videoSize: sourceSize)
    }

    // MARK: Vertical zoom and aim

    /// True for a landscape (or wider) clip: Vertical asks for zoom and aim first.
    var canFrame: Bool { sourceSize.map(VerticalFraming.applies(to:)) ?? false }

    /// The slider's top: zooming further would stretch the video more than about 1.5×.
    var maxZoom: Double { sourceSize.map { VerticalFraming.maxZoom(videoSize: $0) } ?? 1 }

    /// True when the slider is held back by the video's resolution and is at that limit.
    var isZoomLimited: Bool { maxZoom < 0.999 && zoom >= maxZoom - 0.005 }

    /// The zoom and aim at the preview's current time: the draft while there is one, otherwise
    /// where the export's window is at that moment (the same `AimMotion` the export uses).
    var framing: VerticalFraming {
        guard let sourceSize else { return VerticalFraming(zoom: zoom, center: draft ?? aimKeys[0].center) }
        if let draft { return VerticalFraming(zoom: zoom, center: draft).clamped(videoSize: sourceSize) }
        return AimPath(keys: aimKeys).motion(zoom: zoom, videoSize: sourceSize).framing(at: preview.currentTime)
            .clamped(videoSize: sourceSize)
    }

    /// The visible part of the clip at the current time, 0...1 from the top-left, for the window
    /// drawn over the video.
    var framingWindow: CGRect {
        guard let sourceSize else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return framing.window(videoSize: sourceSize)
    }

    func setZoom(_ zoom: Double) {
        guard let sourceSize else { return }
        self.zoom = VerticalFraming(zoom: zoom).clamped(videoSize: sourceSize).zoom
        // How far the window may stray and how fast it may move depend on the zoom.
        if isAutoFollowing, motion != nil { applyAutoFollow(persist: false) }
    }

    // MARK: Framing presets (decision 0032)

    /// Wide / Medium / Tight as they differ on this clip; fewer when its resolution can't zoom far.
    var framingPresets: [FramingPreset] {
        sourceSize.map { FramingPreset.distinct(videoSize: $0) } ?? []
    }

    /// The preset the zoom is on; nil after the Advanced slider moved it elsewhere.
    var selectedPreset: FramingPreset? {
        guard let sourceSize else { return nil }
        return framingPresets.first { abs($0.zoom(videoSize: sourceSize) - zoom) < 0.005 }
    }

    func selectPreset(_ preset: FramingPreset) {
        guard let sourceSize else { return }
        setZoom(preset.zoom(videoSize: sourceSize))
        if isAutoFollowing, motion != nil { persistAim() }
    }

    /// The share of the clip's width the frame keeps, in percent rounded to 5 (for "Shows about 45%").
    var widthSharePercent: Int {
        guard let sourceSize else { return 100 }
        let share = FramingPreset.widthShare(zoom: zoom, videoSize: sourceSize)
        return Int((share * 20).rounded()) * 5
    }

    /// Tight, or one aim for the whole clip while the frame crops the sides: a player near an edge
    /// can end up outside it.
    var mayCutOffSides: Bool {
        guard let sourceSize, FramingPreset.widthShare(zoom: zoom, videoSize: sourceSize) < 0.99 else { return false }
        return selectedPreset == .tight || (aimKeys.count == 1 && !isAutoFollowing && !isFindingAction)
    }

    // MARK: Auto-follow (decision 0033)

    /// The switch: on scans the clip (or uses the saved scan) and replaces the points with ones that
    /// follow the motion; off goes back to one centered aim, as before auto-follow.
    func setAutoFollow(_ on: Bool) {
        guard canFrame else { return }
        if on {
            autoDeclined = false
            startAutoFollow()
        } else {
            autoTask?.cancel()
            autoTask = nil
            autoFollow = .off
            aimOrigin = .manual
            autoDeclined = true
            draft = nil
            aimKeys = [AimPath.Key(time: 0, center: CGPoint(x: 0.5, y: 0.5))]
            persistAim()
        }
    }

    /// Waits for the scan in progress (tests).
    func finishAutoFollow() async {
        await autoTask?.value
    }

    private func startAutoFollow() {
        autoTask?.cancel()
        draft = nil
        if motion != nil {
            applyAutoFollow(persist: true)
            return
        }
        autoFollow = .finding(0)
        let source = source, clipID = clipID, caches = timeline != nil
        // The scan reports from its own thread; the percentage is shown here.
        let session = self
        let report: @Sendable (Double) -> Void = { value in
            Task { @MainActor in
                if case .finding = session.autoFollow { session.autoFollow = .finding(value) }
            }
        }
        autoTask = Task { [weak self] in
            let samples: [MotionSample]
            if caches, let saved = StorageManager.loadMotionScan(forClipID: clipID, source: source) {
                samples = saved
            } else {
                do {
                    samples = try await MotionScanQueue.shared.scan(source, progress: report)
                } catch {
                    guard !Task.isCancelled, let self else { return }
                    Self.log.error("Auto-follow scan failed: \(error.localizedDescription, privacy: .public)")
                    self.autoFollow = .failed
                    self.aimOrigin = .manual
                    return
                }
                if caches { StorageManager.saveMotionScan(samples, forClipID: clipID, source: source) }
            }
            guard !Task.isCancelled, let self else { return }
            self.motion = samples
            self.applyAutoFollow(persist: true)
        }
    }

    /// Points from the scan at the current zoom; they are the clip's aim points from then on.
    private func applyAutoFollow(persist: Bool) {
        guard let sourceSize, let motion else { return }
        aimKeys = AutoAim.keys(from: motion, zoom: zoom, videoSize: sourceSize)
        aimOrigin = .automatic
        autoFollow = .on
        if persist { persistAim() }
    }

    /// A hand edit: the points stay, as manual ones, and auto-follow stops changing them.
    private func makeManual() {
        guard aimOrigin == .automatic || isFindingAction else { return }
        autoTask?.cancel()
        autoTask = nil
        aimOrigin = .manual
        autoFollow = .off
        autoDeclined = true
    }

    // MARK: Aim points (decision 0028)

    /// How near the playhead must be to a point to be on it.
    static let pointTolerance = 0.2

    /// The point being edited: the one under the playhead, or the only one (it aims the whole clip).
    var selectedPoint: Int? {
        if aimKeys.count == 1 { return 0 }
        let nearest = aimKeys.indices.min { abs(aimKeys[$0].time - preview.currentTime) < abs(aimKeys[$1].time - preview.currentTime) }
        return nearest.flatMap { abs(aimKeys[$0].time - preview.currentTime) <= Self.pointTolerance ? $0 : nil }
    }

    /// True when the playhead is on a point (with one point, only at that point's time).
    var isOnPoint: Bool {
        aimKeys.contains { abs($0.time - preview.currentTime) <= Self.pointTolerance }
    }

    var canAddPoint: Bool { !isOnPoint && aimKeys.count < AimTrack.manualLimit && preview.duration > 0 }
    var isAtPointLimit: Bool { aimKeys.count >= AimTrack.manualLimit }
    var canDeletePoint: Bool { aimKeys.count > 1 && isOnPoint }

    /// Moves the window by a fraction of the clip's width and height. On a point (or with only
    /// one), that point's aim moves; between points the drag makes a draft to add as a point.
    func moveWindow(by delta: CGSize) {
        guard let sourceSize else { return }
        let start = framing.center
        let moved = VerticalFraming(zoom: zoom, center: start).moved(by: delta, videoSize: sourceSize).center
        if draft == nil, let index = selectedPoint {
            if aimKeys.count > 1, abs(preview.currentTime - aimKeys[index].time) > 0.001 {
                // Show the point's own moment while its aim moves.
                preview.seek(to: aimKeys[index].time)
            }
            makeManual()
            aimKeys[index].center = moved
            aimChanged = true
        } else {
            draft = moved
        }
    }

    /// The drag ended: a moved point is saved.
    func endMove() {
        if aimChanged { persistAim() }
    }

    /// Adds a point at the current time with the window's aim (the draft, if one was dragged).
    func addPoint() {
        guard canAddPoint else { return }
        let time = preview.currentTime
        let center = framing.center
        makeManual()
        aimKeys = AimPath(keys: aimKeys + [AimPath.Key(time: time, center: center)]).keys
        draft = nil
        persistAim()
    }

    func deletePoint() {
        guard canDeletePoint, let index = selectedPoint else { return }
        makeManual()
        aimKeys.remove(at: index)
        persistAim()
    }

    /// Tapping a point's mark: go to its moment.
    func selectPoint(_ index: Int) {
        guard aimKeys.indices.contains(index) else { return }
        seek(to: aimKeys[index].time)
    }

    /// Dragging a point's mark along the timeline. It stays between its neighbors, at least
    /// `pointTolerance` from each, so the order never changes.
    func movePoint(_ index: Int, to time: Double) {
        guard aimKeys.indices.contains(index) else { return }
        let low = index > 0 ? aimKeys[index - 1].time + Self.pointTolerance : 0
        let high = index < aimKeys.count - 1 ? aimKeys[index + 1].time - Self.pointTolerance : preview.duration
        guard low <= high else { return }
        makeManual()
        aimKeys[index].time = min(max(time, low), high)
        aimChanged = true
        seek(to: aimKeys[index].time)
    }

    /// Scrubbing. A draft not added as a point is dropped.
    func seek(to seconds: Double) {
        draft = nil
        preview.seek(to: seconds)
    }

    func togglePlay() {
        draft = nil
        preview.togglePlay()
    }

    /// Saves the points to the clip, marked auto or manual. One centered point is the same as no
    /// points at all and stores nothing, unless auto-follow was turned off for this clip: then it's
    /// stored as a manual choice, so auto-follow doesn't start again next time (decision 0033).
    private func persistAim() {
        aimChanged = false
        guard let timeline, let saveAim else { return }
        let isPlain = aimKeys.count == 1 && abs(aimKeys[0].center.x - 0.5) < 0.0005 && abs(aimKeys[0].center.y - 0.5) < 0.0005
        let origin: AimTrack.Origin = isAutoFollowing ? .automatic : .manual
        saveAim(isPlain && origin == .manual && !autoDeclined ? nil : AimTrack(points: aimKeys.map {
            AimPoint(time: timeline.gameTime($0.time), x: $0.center.x, y: abs($0.center.y - 0.5) < 0.0005 ? nil : $0.center.y)
        }, origin: origin))
    }

    /// Back to the format list without saving.
    func cancelFraming() {
        if phase == .framing {
            autoTask?.cancel()
            preview.pause()
            draft = nil
            phase = .choosing
        }
    }

    /// True when Original has to be rendered to add the label (slower than saving the clip as it is).
    var addsLabel: Bool { label != nil }

    /// True when Original has to be rendered at all (label, mark or end card).
    var rendersOriginal: Bool { !additions.isEmpty }

    var isSharing: Bool { destination == .share }
    var actionTitle: String { isSharing ? "Share" : "Save to Photos" }
    var actionSymbol: String { isSharing ? "square.and.arrow.up" : "square.and.arrow.down" }
    var isBusy: Bool { phase == .exporting || phase == .saving || phase == .sharing }

    func load() async {
        defer { isLoaded = true }
        sourceSize = try? await SlowMoComposer.displaySize(of: source)
        guard canFrame, let sourceSize else { return }
        if !zoomSet {
            zoomSet = true
            zoom = FramingPreset.starting(videoSize: sourceSize).zoom(videoSize: sourceSize)
        }
        await preview.load(source)
        // One point: the middle of the clip, as before. More: the first point.
        preview.seek(to: aimKeys.count == 1 ? preview.duration / 2 : aimKeys[0].time)
        // Auto-follow: kept on for a clip it already follows, and on by itself for a clip with no aim yet.
        if isAutoFollowing || (followsByDefault && !hasStoredAim && motion == nil) {
            startAutoFollow()
        }
    }

    /// Picking a format in the list: Vertical of a landscape clip goes to zoom and aim first.
    func choose(_ format: ExportFormat) {
        guard !isBusy else { return }
        if format == .vertical, canFrame {
            phase = .framing
        } else {
            export(format)
        }
    }

    func export(_ format: ExportFormat) {
        guard !isBusy else { return }
        if format == .vertical, canFrame {
            preview.pause()
        }
        self.format = format
        progress = 0
        // Reserve the operation synchronously so rapid taps cannot start two exports.
        phase = .exporting
        task = Task { await run(format) }
    }

    /// Stops the render; the partial file is removed and nothing is saved.
    func cancel() {
        guard phase != .sharing else { return }
        task?.cancel()
    }

    /// The sheet closed: stops the render, the scan and the preview.
    func close() {
        cancel()
        autoTask?.cancel()
        preview.stop()
    }

    /// Waits for the current export (tests).
    func finish() async {
        await task?.value
    }

    private func run(_ format: ExportFormat) async {
        // Ask before rendering, so a refusal doesn't cost the parent a wait.
        if !isSharing {
            guard await photos.requestAddAccess() == .granted else {
                phase = .denied
                return
            }
        }
        guard !Task.isCancelled else {
            phase = returnPhase(for: format)
            return
        }

        let plan = plan(for: format)
        if plan.isUnchangedSource {
            // Nothing to render: save the clip itself, no temporary file.
            await save(source, format: format)
            return
        }

        let key = cacheKey(for: plan)
        if let key, let cached = LabelledExportCache.shared.file(for: key) {
            // Same clip, label and quality as last time: the copy is already made.
            await save(cached, format: format)
            return
        }

        phase = .exporting
        renderStartedAt = .now
        let destination = StorageManager.makeExportURL(clipID: clipID, format: format)
        do {
            try await ClipExtractor.exportForSharing(plan, to: destination) { [weak self] value in
                self?.progress = value
            }
        } catch is CancellationError {
            StorageManager.removeExport(at: destination)
            phase = returnPhase(for: format)
            return
        } catch {
            StorageManager.removeExport(at: destination)
            Self.log.error("Export failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed(error.localizedDescription)
            return
        }
        guard !Task.isCancelled else {
            StorageManager.removeExport(at: destination)
            phase = returnPhase(for: format)
            return
        }
        if isSharing && format == .vertical {
            // Own only this new export. Existing cached copies belong to their cache.
            await save(destination, format: format)
            StorageManager.removeExport(at: destination)
        } else if let key {
            // Kept for the next save or share of this clip; launch cleanup removes it otherwise.
            LabelledExportCache.shared.store(destination, for: key)
            await save(destination, format: format)
        } else {
            await save(destination, format: format)
            StorageManager.removeExport(at: destination)
        }
    }

    /// Where a cancelled render goes back to: the zoom and aim screen, as left, for a framed Vertical.
    private func returnPhase(for format: ExportFormat) -> Phase {
        format == .vertical && canFrame ? .framing : .choosing
    }

    private func save(_ url: URL, format: ExportFormat) async {
        guard !Task.isCancelled else {
            phase = returnPhase(for: format)
            return
        }
        if isSharing {
            phase = .sharing
            await sharer.share(url)
            phase = .shareClosed
            return
        }
        phase = .saving
        do {
            try await photos.saveVideo(at: url)
            phase = .saved(format)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
