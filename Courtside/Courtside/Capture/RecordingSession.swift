import AVFoundation
import OSLog
import QuartzCore
import SwiftData

/// Drives live recording: creates the `Game` (or adds the next part to one), writes `Mark` rows
/// as the parent taps, and makes sure every way recording can end leaves a saved game.
@MainActor @Observable
final class RecordingSession {
    enum Phase: Equatable {
        case preparing
        case ready
        case recording
        case finishing
        case finished
        case failed(String)
    }

    private static let log = Logger(subsystem: "Courtside", category: "Recording")
    static let debounceInterval: CFTimeInterval = 2
    static let idleDimAfter: CFTimeInterval = 30
    static let lowDiskStopBytes: Int64 = 1_000_000_000
    static let diskPollInterval: Duration = .seconds(60)
    /// Taps are ignored this long after the app comes back to the front or the screen appears, so
    /// the touch that wakes the phone doesn't mark a moment.
    static let wakeGuard: CFTimeInterval = 1
    /// After a touch that only woke the dimmed screen, a second touch this soon marks the moment of
    /// the first one (decision 0035).
    static let backdateWindow: CFTimeInterval = 3

    /// What a touch on the recording screen did.
    enum TouchResult: Equatable {
        /// Nothing: not recording, debounced, or just after the app came back.
        case ignored
        /// Woke the dimmed screen; no mark.
        case woke
        case marked
    }

    private(set) var phase: Phase = .preparing
    private(set) var failureNeedsSettings = false
    private(set) var preflightIssues: [RecordingPreflight.Issue] = []
    private(set) var elapsed: Double = 0
    private(set) var markCount = 0
    /// Recent taps Undo can remove — the same stack playback marking uses (decision 0014).
    let undo = MarkUndoStack()
    private(set) var isDimmed = false
    private(set) var thermalWarning: String?
    private(set) var game: Game?
    /// The part being (or last) recorded: Part 1 of a new game, or the next part of `game`.
    private(set) var part: GamePart?
    /// Why recording stopped, when the parent didn't stop it.
    private(set) var endNote: String?
    /// The lens in use and the ones this phone has (decision 0026). Known once ready.
    private(set) var lens: CameraLens?
    private(set) var availableLenses: [CameraLens] = []
    private(set) var isSwitchingLens = false

    @ObservationIgnored let service: RecordingService
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let freeSpace: () -> Int64
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clock: () -> CFTimeInterval
    @ObservationIgnored private var lastMarkAt: CFTimeInterval = -.greatestFiniteMagnitude
    @ObservationIgnored private var lastInteraction: CFTimeInterval = 0
    @ObservationIgnored private var marksBlockedUntil: CFTimeInterval = -.greatestFiniteMagnitude
    /// The last touch that only woke the screen: when it happened and where the recording was then.
    @ObservationIgnored private var wakeTouch: (at: CFTimeInterval, offset: Double)?
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var diskTask: Task<Void, Never>?
    @ObservationIgnored private var thermalObserver: NSObjectProtocol?

    init(
        service: RecordingService,
        context: ModelContext,
        freeSpace: @escaping () -> Int64 = StorageManager.availableCapacity,
        clock: @escaping () -> CFTimeInterval = CACurrentMediaTime,
        defaults: UserDefaults = .standard,
        game: Game? = nil
    ) {
        self.game = game
        self.service = service
        self.context = context
        self.freeSpace = freeSpace
        self.defaults = defaults
        self.clock = clock
    }

    var canStart: Bool {
        phase == .ready && !isSwitchingLens && !preflightIssues.contains(where: \.blocksRecording)
    }

    /// The lens can change only before recording starts, and only on a phone with more than one.
    var canChooseLens: Bool {
        phase == .ready && !isSwitchingLens && availableLenses.count > 1
    }

    // MARK: Lifecycle

    func prepare(preflight: [RecordingPreflight.Issue]) async {
        preflightIssues = preflight
        service.onUnexpectedFinish = { [weak self] url, duration in
            self?.recordingEndedUnexpectedly(url: url, duration: duration)
        }
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            let state = ProcessInfo.processInfo.thermalState
            MainActor.assumeIsolated { self?.thermalWarning = RecordingPreflight.thermalWarning(for: state) }
        }
        thermalWarning = RecordingPreflight.thermalWarning(for: ProcessInfo.processInfo.thermalState)
        do {
            try await service.prepare(preferredLens: LensSettings.saved(in: defaults))
            lens = service.lens
            availableLenses = service.availableLenses
            phase = .ready
        } catch {
            failureNeedsSettings = (error as? RecordingError)?.needsSettings ?? false
            phase = .failed(error.localizedDescription)
        }
    }

    /// Switches lens and remembers the choice for next time. Ignored once recording has started.
    func selectLens(_ newLens: CameraLens) async {
        guard canChooseLens, newLens != lens, availableLenses.contains(newLens) else { return }
        isSwitchingLens = true
        defer { isSwitchingLens = false }
        do {
            try await service.selectLens(newLens)
            LensSettings.save(newLens, in: defaults)
        } catch {
            Self.log.error("Lens switch failed: \(error.localizedDescription)")
        }
        lens = service.lens
    }

    func start() async {
        guard canStart else { return }
        do {
            let url = try await service.startRecording()
            let now = Date()
            if let game {
                // Recording into a game that already exists (opened from it, or recorded again
                // after a stop): the file becomes its next part, like Add Video (decision 0022).
                let part = GamePart(
                    index: game.nextPartIndex,
                    videoFilename: url.lastPathComponent,
                    durationSeconds: 0,
                    videoFileSize: 0,
                    recordedAt: now
                )
                context.insert(part)
                part.game = game
                self.part = part
            } else {
                // Created as soon as the file exists, so a crash mid-game still has a record.
                let game = Game(
                    // Details are filled in after the game; never ask for them before recording.
                    label: "",
                    recordedAt: now,
                    videoFilename: url.lastPathComponent,
                    durationSeconds: 0,
                    source: .recorded,
                    videoFileSize: 0,
                    team: LabelSettings.myTeam
                )
                context.insert(game)
                self.game = game
                part = game.orderedParts.first
            }
            try? context.save()
            markCount = 0
            elapsed = 0
            endNote = nil
            lastMarkAt = -.greatestFiniteMagnitude
            wakeTouch = nil
            phase = .recording
            touch()
            startTicking()
            startWatchingDisk()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Stops and saves. `reason` is shown afterwards when the parent didn't choose to stop.
    func stop(reason: String? = nil) async {
        guard phase == .recording else { return }
        phase = .finishing
        endNote = reason
        stopBackgroundWork()
        do {
            let result = try await service.stopRecording()
            await finalize(url: result.url, reportedDuration: result.duration)
        } catch {
            // Recording had already ended on its own; save what's there.
            Self.log.error("Stop failed: \(error.localizedDescription); saving what was recorded")
            if let part {
                await finalize(url: StorageManager.videoURL(for: part), reportedDuration: elapsed)
            }
        }
    }

    /// Leaving the screen (backgrounding) stops and saves, rather than risking the file.
    func handleBackground() async {
        await stop(reason: "Recording stopped when \(AppInfo.name) left the screen. Everything up to that point is saved.")
    }

    func checkDiskSpace() async {
        guard phase == .recording, freeSpace() < Self.lowDiskStopBytes else { return }
        await stop(reason: "Recording stopped because the phone is almost out of space. Everything up to that point is saved.")
    }

    /// After a stop, back to the start button with the camera still running: the next recording is
    /// the next part of the same game.
    func recordAgain() {
        guard phase == .finished, game != nil else { return }
        undo.clear()
        isDimmed = false
        phase = .ready
    }

    func shutdown() {
        stopBackgroundWork()
        undo.clear()
        if let thermalObserver { NotificationCenter.default.removeObserver(thermalObserver) }
        thermalObserver = nil
        service.shutdown()
    }

    private func recordingEndedUnexpectedly(url: URL, duration: Double) {
        guard phase == .recording else { return }
        phase = .finishing
        stopBackgroundWork()
        endNote = "Recording stopped on its own — usually a phone call or the camera being needed elsewhere. Everything up to that point is saved."
        Task { await finalize(url: url, reportedDuration: duration) }
    }

    private func finalize(url: URL, reportedDuration: Double) async {
        guard let part else {
            phase = .finished
            return
        }
        let asset = AVURLAsset(url: url)
        let loaded = (try? await asset.load(.duration).seconds) ?? 0
        let duration = loaded.isFinite && loaded > 0 ? loaded : max(reportedDuration, elapsed)
        let size = StorageManager.fileSize(at: url)
        part.durationSeconds = duration
        part.videoFileSize = size
        // The game's own fields from before parts mirror Part 1 only.
        if let game, part.index == game.orderedParts.first?.index {
            game.legacyDurationSeconds = duration
            game.legacyVideoFileSize = size
        }
        try? context.save()
        elapsed = duration
        undo.clear()
        isDimmed = false
        phase = .finished
        Self.log.info("Saved recording: \(duration)s, \(self.markCount) marks")
    }

    // MARK: Marking

    /// A touch on the recording screen (decision 0035). On the dimmed screen it only wakes it; a
    /// second touch within `backdateWindow` then marks the moment of the first. Awake, it marks.
    @discardableResult
    func screenTouched() -> TouchResult {
        guard phase == .recording else { return .ignored }
        let now = clock()
        if isDimmed {
            wakeTouch = (now, service.mark())
            touch()
            return .woke
        }
        if let wake = wakeTouch, now - wake.at <= Self.backdateWindow {
            wakeTouch = nil
            return placeMark(at: wake.offset) ? .marked : .ignored
        }
        wakeTouch = nil
        return placeMark() ? .marked : .ignored
    }

    /// Records a mark at the current recording time. Returns false if debounced or not recording.
    @discardableResult
    func placeMark() -> Bool {
        placeMark(at: nil)
    }

    /// A mark at `offset` seconds into the part, or now when nil.
    private func placeMark(at offset: Double?) -> Bool {
        guard phase == .recording, let game else { return false }
        touch()
        let now = clock()
        guard now >= marksBlockedUntil else { return false }
        guard now - lastMarkAt >= Self.debounceInterval else { return false }
        lastMarkAt = now

        let mark = Mark(offsetSeconds: offset ?? service.mark())
        context.insert(mark)
        mark.game = game
        mark.part = part ?? game.orderedParts.first
        try? context.save()
        markCount += 1

        undo.push(mark.id)
        return true
    }

    var canUndo: Bool { undo.canUndo }

    /// Removes the most recent undoable tap, found by its identifier. Repeatable.
    func undoLastMark() {
        guard let game else { return }
        touch()
        while let id = undo.popLatest() {
            guard let mark = game.marks.first(where: { $0.id == id }) else { continue }
            context.delete(mark)
            try? context.save()
            markCount = max(0, markCount - 1)
            lastMarkAt = -.greatestFiniteMagnitude
            return
        }
    }

    func refocus() {
        touch()
        service.refocus()
    }

    /// The app just came to the front or the recording screen just appeared: the next
    /// `wakeGuard` seconds of taps only wake the screen.
    func ignoreTapsBriefly() {
        marksBlockedUntil = clock() + Self.wakeGuard
    }

    /// Any interaction wakes the screen and restarts the idle clock.
    func touch() {
        lastInteraction = clock()
        isDimmed = false
    }

    /// Updates elapsed time and the idle dim. Called twice a second while recording.
    func tick() {
        guard phase == .recording else { return }
        elapsed = service.mark()
        if !isDimmed, RecordingSettings.dimsWhileRecording(in: defaults), clock() - lastInteraction >= Self.idleDimAfter {
            isDimmed = true
        }
    }

    // MARK: Background work

    private func startTicking() {
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func startWatchingDisk() {
        diskTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.diskPollInterval)
                guard !Task.isCancelled else { return }
                await self?.checkDiskSpace()
            }
        }
    }

    private func stopBackgroundWork() {
        tickTask?.cancel()
        diskTask?.cancel()
        tickTask = nil
        diskTask = nil
    }
}
