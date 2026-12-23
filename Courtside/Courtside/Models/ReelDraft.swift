import Foundation

/// Versioned, local editing instructions. Clip IDs refer to the existing library; no videos are copied.
struct ReelDraft: Codable, Identifiable, Equatable {
    struct Entry: Codable, Equatable {
        var clipID: UUID
        var usesSlowMo: Bool
        var playerHighlight: PlayerHighlight? = nil
        /// Absent in older drafts, which continue to resolve current clip choices.
        var highlightWasSaved: Bool? = nil
    }
    struct State: Codable, Equatable {
        var gameID: UUID?
        var isRecap: Bool
        var entries: [Entry]
        var title: String
        var showsTitle: Bool
        var format: String
        var zoom: String
        var showsLabels: Bool
        var endCard: String
        var sound: String
        var musicFilename: String?
        var musicName: String?
    }
    var version = 1
    var id: UUID
    var updatedAt: Date
    var state: State
    var displayTitle: String { state.title.nonEmpty ?? (state.isRecap ? "Untitled recap" : "Untitled reel") }
}

enum ReelDraftError: LocalizedError {
    case unreadable
    var errorDescription: String? { "A saved reel could not be read. Its files have been kept. Try again after updating the app." }
}

extension StorageManager {
    private static func draftURL(_ id: UUID, in directory: URL) -> URL {
        directory.appending(path: id.uuidString + ".json")
    }
    private static func draftMusicURL(_ filename: String, in directory: URL) throws -> URL {
        guard filename.hasPrefix("music-"), !filename.contains("/"), !filename.contains("\\"),
              filename != ".", filename != ".." else { throw ReelDraftError.unreadable }
        return directory.appending(path: filename)
    }
    static func loadReelDrafts(in directory: URL = reelDraftsDirectory) throws -> [ReelDraft] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { url in
                let draft = try JSONDecoder().decode(ReelDraft.self, from: Data(contentsOf: url))
                guard draft.version == 1, url.lastPathComponent == draft.id.uuidString + ".json" else {
                    throw ReelDraftError.unreadable
                }
                if let name = draft.state.musicFilename { _ = try draftMusicURL(name, in: directory) }
                return draft
            }.sorted { $0.updatedAt > $1.updatedAt }
    }
    /// Copy music first, atomically replace the manifest, then remove only the old draft-owned song.
    /// A failed save leaves the earlier draft and its music intact.
    static func saveReelDraft(_ draft: ReelDraft, musicSource: URL?, in directory: URL = reelDraftsDirectory) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let manifest = draftURL(draft.id, in: directory)
        let previous: ReelDraft?
        if FileManager.default.fileExists(atPath: manifest.path) {
            previous = try JSONDecoder().decode(ReelDraft.self, from: Data(contentsOf: manifest))
            guard previous?.version == 1 else { throw ReelDraftError.unreadable }
        } else { previous = nil }
        var saved = draft
        var copied: URL?
        do {
            if let musicSource {
                let name = "music-\(UUID().uuidString).\(musicSource.pathExtension.isEmpty ? "m4a" : musicSource.pathExtension)"
                let target = try draftMusicURL(name, in: directory)
                try FileManager.default.copyItem(at: musicSource, to: target)
                copied = target
                saved.state.musicFilename = name
            } else { saved.state.musicFilename = nil }
            try JSONEncoder().encode(saved).write(to: manifest, options: .atomic)
        } catch {
            if let copied { try? FileManager.default.removeItem(at: copied) }
            throw error
        }
        if let name = previous?.state.musicFilename, let old = try? draftMusicURL(name, in: directory) {
            try? FileManager.default.removeItem(at: old)
        }
    }
    static func copyReelDraftMusic(_ draft: ReelDraft, in directory: URL = reelDraftsDirectory) throws -> String? {
        guard let filename = draft.state.musicFilename else { return nil }
        return try saveReelMusic(fromFile: draftMusicURL(filename, in: directory))
    }
    /// The manifest and its music only. Clip and game files are never touched.
    static func deleteReelDraft(_ draft: ReelDraft, in directory: URL = reelDraftsDirectory) throws {
        let manifest = draftURL(draft.id, in: directory)
        // Read the latest manifest, so a stale list cannot delete another revision's wrong song.
        let current = try JSONDecoder().decode(ReelDraft.self, from: Data(contentsOf: manifest))
        guard current.id == draft.id, current.version == 1 else { throw ReelDraftError.unreadable }
        let music = try current.state.musicFilename.map { try draftMusicURL($0, in: directory) }
        try FileManager.default.removeItem(at: manifest)
        if let music { try? FileManager.default.removeItem(at: music) }
    }
}
