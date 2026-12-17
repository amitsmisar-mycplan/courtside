import QuartzCore
import SwiftData

/// The selected game in the Mac window (decision 0040): one part playing in the detail player, marked
/// through the phone's own `MarkingSession` (same debounce, same Mark rows, same Undo), with that part's
/// Find Moments review beside it. The window shows state and sends intents.
@MainActor @Observable
final class MacGameSession {
    let game: Game
    private(set) var marking: MarkingSession?
    private(set) var moments: MomentReviewSession?
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let clock: () -> CFTimeInterval

    init(game: Game, context: ModelContext, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.game = game
        self.context = context
        self.clock = clock
        if let part = game.orderedParts.first(where: \.isVideoAvailable) {
            select(part)
        }
    }

    var part: GamePart? { marking?.part }

    // MARK: Parts

    /// Plays `part` in the detail player, with its moments beside it.
    func select(_ part: GamePart) {
        guard part.isVideoAvailable, part !== self.part else { return }
        tearDown()
        marking = MarkingSession(game: game, part: part, context: context, clock: clock)
        let moments = MomentReviewSession(part: part, context: context, loopsPreview: false)
        self.moments = moments
        // Earlier results are listed straight away; a new scan waits for Find Moments.
        if moments.hasResults { moments.appear() }
    }

    /// Stop readers before deleting the selected source, then show another available part.
    func deleteVideo(of part: GamePart) throws {
        // A scan on a previously selected part can still be winding down after cancellation.
        guard !MomentFinder.isBusy else { throw VideoDeletionError.scanInProgress }
        let wasSelected = part === self.part
        if wasSelected { tearDown() }
        defer {
            if wasSelected, let next = game.orderedParts.first(where: \.isVideoAvailable) {
                select(next)
            }
        }
        try StorageManager.deletePartVideo(part, in: context)
    }

    private enum VideoDeletionError: LocalizedError {
        case scanInProgress
        var errorDescription: String? { "Stop Find Moments and wait for it to finish before deleting a video." }
    }

    // MARK: Clips (decision 0041)

    /// Clips picked in the clips area for Export Selected; empty exports all of them.
    var selectedClipIDs: Set<UUID> = []

    func toggleSelection(_ clip: Clip) {
        if selectedClipIDs.contains(clip.id) { selectedClipIDs.remove(clip.id) } else { selectedClipIDs.insert(clip.id) }
    }

    /// The picked clips in the clips area's order; all of the game's when none are picked.
    var clipsToExport: [Clip] {
        let clips = game.sortedClips
        let picked = clips.filter { selectedClipIDs.contains($0.id) }
        return picked.isEmpty ? clips : picked
    }

    // MARK: Player

    func togglePlayback() { marking?.togglePlayback() }

    func pause() { marking?.player.pause() }

    func step(by seconds: Double) {
        guard let marking else { return }
        marking.seek(to: marking.currentTime + seconds)
    }

    @discardableResult
    func mark() -> Bool { marking?.placeMark() ?? false }

    var canUndoMark: Bool { marking?.canUndo ?? false }

    func undoMark() { marking?.undoLastMark() }

    /// Runs a shortcut that belongs to the player or the moments panel.
    func perform(_ shortcut: MacShortcut) {
        switch shortcut {
        case .playPause: togglePlayback()
        case .mark: mark()
        case .undoMark: undoMark()
        case .acceptMoment: if let selected = moments?.selected { accept(selected) }
        case .dismissMoment: if let selected = moments?.selected { dismiss(selected) }
        case .back5, .forward5, .back1, .forward1: step(by: shortcut.stepSeconds ?? 0)
        case .importGame: break
        }
    }

    // MARK: Moments

    /// Find Moments applies before the first scan has finished, and not while one runs.
    var canFindMoments: Bool {
        guard let moments, part?.isVideoAvailable == true else { return false }
        return !moments.hasResults && moments.finder.phase != .running
    }

    func findMoments() {
        guard canFindMoments else { return }
        moments?.find()
    }

    /// Plays the moment's clip window in the detail player.
    func watch(_ moment: SuggestedMoment) {
        guard let moments else { return }
        moments.select(moment)
        play(moments.window(for: moment))
    }

    func accept(_ moment: SuggestedMoment) {
        decide(moment) { $0.accept(moment) }
    }

    func dismiss(_ moment: SuggestedMoment) {
        decide(moment) { $0.dismiss(moment) }
    }

    /// The review moves on to the next pending moment; the player follows it.
    private func decide(_ moment: SuggestedMoment, _ action: (MomentReviewSession) -> Void) {
        guard let moments else { return }
        action(moments)
        if let next = moments.selected, next.id != moment.id {
            play(moments.window(for: next))
        }
    }

    private func play(_ window: ClipWindow) {
        guard let marking else { return }
        marking.seek(to: window.start)
        if !marking.isPlaying { marking.togglePlayback() }
    }

    // MARK: Closing

    /// Another game or part was chosen, or the window closed.
    func tearDown() {
        marking?.tearDown()
        moments?.close()
        marking = nil
        moments = nil
    }
}
