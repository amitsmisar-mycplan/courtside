import Foundation
import SwiftData
import UniformTypeIdentifiers

/// What an import made: a new game, or the next part of an existing one (decision 0022).
enum ImportOutcome {
    case newGame(Game)
    case addedPart(GamePart)
}

/// Runs one import request: copies the video through `VideoImporter` (copy, never reference; free-space
/// check; progress; cancel) and then creates the game or adds the part. The import sheet and the Mac's
/// drag and drop both come here, so there is one import path.
enum GameImporter {
    @MainActor
    static func run(
        _ request: ImportRequest,
        in context: ModelContext,
        progress report: @escaping @Sendable (Double) -> Void
    ) async throws -> ImportOutcome {
        let video: ImportedVideo
        switch request.source {
        case .photos(let item):
            video = try await VideoImporter.importFromPhotos(item, progress: report)
        case .file(let url):
            video = try await VideoImporter.importFromFile(at: url, progress: report)
        }
        if let target = request.addingTo {
            return .addedPart(try StorageManager.addPart(video, to: target, in: context))
        }
        let game = Game(
            id: video.videoID,
            label: "",
            recordedAt: video.createdAt ?? .now,
            videoFilename: video.filename,
            durationSeconds: video.durationSeconds,
            source: .imported,
            videoFileSize: video.fileSize,
            team: LabelSettings.myTeam
        )
        context.insert(game)
        try context.save()
        return .newGame(game)
    }

    /// Files dropped on the Mac window, as import requests: videos only, in the order dropped. Dropped
    /// on a game, each becomes its next part; anywhere else, each becomes a new game.
    static func requests(forDropped urls: [URL], addingTo game: Game? = nil) -> [ImportRequest] {
        urls.filter(isVideoFile).map { ImportRequest(source: .file($0), addingTo: game) }
    }

    static func isVideoFile(_ url: URL) -> Bool {
        guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .movie) || type.conforms(to: .video)
    }
}
