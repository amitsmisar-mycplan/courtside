import Foundation
import SwiftData

/// Videos dropped on the Mac window, or picked with File > Import Game…, copied in one at a time
/// (decision 0040). Each goes through `GameImporter`, so through `VideoImporter`'s copy: copy, never
/// reference, security-scoped access balanced, free space checked per file, with progress. Cancel stops
/// the copy in progress and drops the rest.
@MainActor @Observable
final class ImportQueue {
    struct Failure: Identifiable {
        let id = UUID()
        let filename: String
        let message: String
    }

    private(set) var pending: [ImportRequest] = []
    private(set) var current: ImportRequest?
    private(set) var progress: Double = 0
    /// How many have finished in this batch, for "2 of 5".
    private(set) var finishedCount = 0
    private(set) var failures: [Failure] = []
    /// The game each new import made, newest last, so the window can show it.
    private(set) var lastNewGame: Game?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private let run: @MainActor (ImportRequest, ModelContext, @escaping @Sendable (Double) -> Void) async throws -> ImportOutcome

    init(
        context: ModelContext,
        run: @escaping @MainActor (ImportRequest, ModelContext, @escaping @Sendable (Double) -> Void) async throws -> ImportOutcome
            = { try await GameImporter.run($0, in: $1, progress: $2) }
    ) {
        self.context = context
        self.run = run
    }

    var isImporting: Bool { current != nil }
    var batchCount: Int { finishedCount + pending.count + (current == nil ? 0 : 1) }

    /// Video files, in the order given: onto `game` each becomes its next part, otherwise each a new game.
    /// Anything that isn't a video is skipped. Returns how many were queued.
    @discardableResult
    func enqueue(_ urls: [URL], addingTo game: Game? = nil) -> Int {
        let requests = GameImporter.requests(forDropped: urls, addingTo: game)
        if !isImporting {
            finishedCount = 0
            failures = []
        }
        pending.append(contentsOf: requests)
        startIfNeeded()
        return requests.count
    }

    func cancel() {
        pending.removeAll()
        worker?.cancel()
    }

    func clearFailures() {
        failures = []
    }

    /// Waits for the queue to empty (tests).
    func waitUntilDone() async {
        while let worker { await worker.value }
    }

    private func startIfNeeded() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            await self?.drain()
            self?.worker = nil
        }
    }

    private func drain() async {
        while !pending.isEmpty, !Task.isCancelled {
            let request = pending.removeFirst()
            current = request
            progress = 0
            do {
                let outcome = try await run(request, context) { [weak self] value in
                    Task { @MainActor in self?.progress = value }
                }
                if case .newGame(let game) = outcome { lastNewGame = game }
            } catch is CancellationError {
                // Cancel: VideoImporter has removed the partial copy.
            } catch {
                if !Task.isCancelled {
                    failures.append(Failure(filename: request.filename, message: error.localizedDescription))
                }
            }
            finishedCount += 1
            current = nil
        }
        pending.removeAll()
    }
}

extension ImportRequest {
    /// The file's name, for progress and errors.
    var filename: String {
        switch source {
        case .file(let url): url.lastPathComponent
        case .photos: "Photos video"
        }
    }
}
