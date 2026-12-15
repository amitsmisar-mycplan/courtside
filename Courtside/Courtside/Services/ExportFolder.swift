import Foundation
import OSLog
import UIKit

/// The Mac's export folder (decision 0041): where finished clips, reels and recaps go, for the
/// founder to hand to organizers. The founder picks it once; the app is sandboxed, so the choice is
/// kept as a security-scoped bookmark in settings, never in a model. This is the only thing besides
/// `StorageManager` that touches a file URL, and the only URL it touches is this folder (and what's in it).
struct ExportFolder {
    static let bookmarkKey = "macExportFolderBookmark"

    /// Why the folder has to be picked (again).
    enum Problem: Equatable {
        /// Never picked.
        case notChosen
        /// Picked, but it was moved, renamed, deleted or is on a drive that isn't connected.
        case missing
        /// The saved choice can't be read any more.
        case unreadable
    }

    enum Status: Equatable {
        case ready(URL)
        case needsChoice(Problem)
    }

    private static let log = Logger(subsystem: "Courtside", category: "ExportFolder")

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Where the folder picker starts: ~/Movies/SnagPlay in the founder's own home, not the sandbox's.
    static var defaultFolder: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(filePath: home, directoryHint: .isDirectory)
            .appending(path: "Movies", directoryHint: .isDirectory)
            .appending(path: AppInfo.name, directoryHint: .isDirectory)
    }

    /// Makes ~/Movies/SnagPlay so the picker can start in it. Only the picker calls this, never a test.
    static func prepareDefaultFolder() {
        try? FileManager.default.createDirectory(at: defaultFolder, withIntermediateDirectories: true)
    }

    var isChosen: Bool { defaults.data(forKey: Self.bookmarkKey) != nil }

    /// The folder, ready to use, or why it has to be picked. A stale bookmark (the folder was moved
    /// or renamed but can still be found) is saved again; one that can't be resolved asks again.
    func status() -> Status {
        guard let data = defaults.data(forKey: Self.bookmarkKey) else { return .needsChoice(.notChosen) }
        var isStale = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: data, options: Self.resolutionOptions, relativeTo: nil, bookmarkDataIsStale: &isStale)
        } catch {
            Self.log.error("Export folder bookmark unreadable: \(error.localizedDescription, privacy: .public)")
            return .needsChoice(.unreadable)
        }
        return Self.withAccess(to: url) {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                return .needsChoice(.missing)
            }
            if isStale {
                guard let fresh = try? Self.bookmark(for: url) else { return .needsChoice(.missing) }
                defaults.set(fresh, forKey: Self.bookmarkKey)
            }
            return .ready(url)
        }
    }

    /// The folder picked in the folder picker (a security-scoped URL), kept for next time.
    func choose(_ url: URL) throws {
        let data = try Self.withAccess(to: url) { try Self.bookmark(for: url) }
        defaults.set(data, forKey: Self.bookmarkKey)
    }

    func forget() {
        defaults.removeObject(forKey: Self.bookmarkKey)
    }

    /// The folder's path for Settings, with the home folder shortened to ~.
    static func displayPath(of url: URL) -> String {
        let path = url.path(percentEncoded: false)
        let home = defaultFolder.deletingLastPathComponent().deletingLastPathComponent().path(percentEncoded: false)
        return path.hasPrefix(home) ? "~/" + path.dropFirst(home.count).trimmingCharacters(in: CharacterSet(charactersIn: "/")) : path
    }

    // MARK: Access

    /// Runs `body` with sandbox access to `url`; access is always given back afterwards.
    static func withAccess<T>(to url: URL, _ body: () throws -> T) rethrows -> T {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        return try body()
    }

    /// Free space on the folder's drive, or nil when it can't be read.
    static func availableCapacity(at url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
        return values?.volumeAvailableCapacity.map(Int64.init)
    }

    /// "Show in Finder": opens the folder holding the exported files in a Finder window. Mac
    /// Catalyst has no way to select the files themselves without an AppKit bundle (decision 0041).
    @MainActor static func open(_ folder: URL) {
        let started = folder.startAccessingSecurityScopedResource()
        UIApplication.shared.open(folder) { _ in
            if started { folder.stopAccessingSecurityScopedResource() }
        }
    }

    // MARK: Bookmarks

    private static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: creationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    // Security scope is a Mac idea; the iPhone build never shows an export folder, but compiles this.
    #if targetEnvironment(macCatalyst)
    private static let creationOptions: URL.BookmarkCreationOptions = .withSecurityScope
    private static let resolutionOptions: URL.BookmarkResolutionOptions = .withSecurityScope
    #else
    private static let creationOptions: URL.BookmarkCreationOptions = []
    private static let resolutionOptions: URL.BookmarkResolutionOptions = []
    #endif
}


/// Why an export to the folder didn't start or didn't finish (decision 0041).
enum FolderExportError: LocalizedError, Equatable {
    case notEnoughSpace(needed: Int64, free: Int64)
    case folderUnavailable

    var errorDescription: String? {
        switch self {
        case .notEnoughSpace(let needed, let free):
            "There isn't enough space in the export folder: this needs about \(Format.bytes(needed)) and its drive has \(Format.bytes(free)) free. Free up space or choose another folder."
        case .folderUnavailable:
            "The export folder can't be found. Choose it again."
        }
    }
}

/// Names and file placement in the export folder (decision 0041): a subfolder per game,
/// readable names, never overwriting, and never a partial file left behind.
extension ExportFolder {
    static let fileExtension = "mov"

    /// Something Finder can show: no slashes or colons, no control characters, no leading dots,
    /// at most 120 characters. Empty becomes `fallback`.
    static func sanitize(_ name: String, fallback: String) -> String {
        var cleaned = name.unicodeScalars.map { scalar -> String in
            if CharacterSet.controlCharacters.contains(scalar) || CharacterSet.newlines.contains(scalar) { return " " }
            if scalar == "/" || scalar == ":" || scalar == "\\" { return "-" }
            return String(scalar)
        }.joined()
        cleaned = cleaned.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        while cleaned.hasPrefix(".") || cleaned.hasPrefix(" ") { cleaned.removeFirst() }
        if cleaned.count > 120 { cleaned = String(cleaned.prefix(120)).trimmingCharacters(in: .whitespaces) }
        return cleaned.isEmpty ? fallback : cleaned
    }

    /// "Eagles vs Lakers 2026-11-01": the game's title and the day it was played.
    static func gameFolderName(title: String, date: Date) -> String {
        sanitize("\(title) \(day(date))", fallback: day(date))
    }

    /// "Eagles vs Lakers - Part 2 - 12.04 to 12.19": the game, the part when there are several, and
    /// where in that part's video the clip is.
    static func clipName(gameTitle: String, partTitle: String?, start: Double, end: Double, slowMo: Bool = false) -> String {
        let parts = [gameTitle, partTitle, "\(time(start)) to \(time(end))", slowMo ? "Slow Mo" : nil].compactMap { $0 }
        return sanitize(parts.joined(separator: " - "), fallback: "Clip")
    }

    /// A clip's file in `format`: Vertical copies end in " - Vertical" (decision 0042). The name is
    /// shortened first, so the ending always fits.
    static func fileName(_ name: String, format: ExportFormat) -> String {
        guard format == .vertical else { return name }
        let suffix = " - Vertical"
        let base = String(name.prefix(120 - suffix.count)).trimmingCharacters(in: .whitespaces)
        return sanitize(base + suffix, fallback: "Clip" + suffix)
    }

    /// A reel's or recap's file: its title, else "Reel" or "Recap".
    static func reelName(title: String, fallback: String) -> String {
        sanitize(title, fallback: fallback)
    }

    /// Minutes and seconds with a dot ("12.04", "1.02.03"), since Finder shows a colon as a slash.
    static func time(_ seconds: Double) -> String {
        let total = max(Int(seconds.rounded(.down)), 0)
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0
            ? String(format: "%d.%02d.%02d", hours, minutes, secs)
            : String(format: "%d.%02d", minutes, secs)
    }

    private static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// `name.mov`, or `name 2.mov`, `name 3.mov`… for the first that isn't taken.
    static func candidate(_ name: String, number: Int, in folder: URL) -> URL {
        let base = number <= 1 ? name : "\(name) \(number)"
        return folder.appending(path: "\(base).\(fileExtension)", directoryHint: .notDirectory)
    }

    /// Copies `file` into `folder` (made if needed) as `name.mov`, numbered if that name is taken.
    /// The copy is written under a hidden temporary name and renamed only when whole, so a failure
    /// leaves nothing in the folder; an existing file is never replaced.
    static func place(_ file: URL, named name: String, in folder: URL) throws -> URL {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let partial = folder.appending(path: ".\(UUID().uuidString).partial.\(fileExtension)", directoryHint: .notDirectory)
        do {
            try manager.copyItem(at: file, to: partial)
            var number = 1
            while true {
                let target = candidate(name, number: number, in: folder)
                if !manager.fileExists(atPath: target.path(percentEncoded: false)) {
                    do {
                        // A rename never replaces: if another file took the name meanwhile, try the next.
                        try manager.moveItem(at: partial, to: target)
                        return target
                    } catch CocoaError.fileWriteFileExists {}
                }
                number += 1
            }
        } catch {
            try? manager.removeItem(at: partial)
            throw error
        }
    }

    /// About how much room an export of these files needs: a re-made copy can come out larger
    /// than its source, so half again as much, plus a little for cards.
    static func estimatedSize(of sources: [URL]) -> Int64 {
        let total = sources.reduce(Int64(0)) { $0 + StorageManager.fileSize(at: $1) }
        return total + total / 2 + 20_000_000
    }

    /// Refuses before anything is made when the folder's drive is too full. An unreadable free space
    /// doesn't block (the copy itself would fail cleanly).
    static func checkSpace(needed: Int64, in folder: URL, freeSpace: (URL) -> Int64?) throws {
        guard let free = freeSpace(folder) else { return }
        if free < needed { throw FolderExportError.notEnoughSpace(needed: needed, free: free) }
    }

    /// Removes what an export wrote before it was cancelled or failed, and any game subfolder it
    /// made that is now empty. Only these files: never anything else in the folder.
    static func removeWritten(_ files: [URL], createdFolders: [URL]) {
        for file in files { try? FileManager.default.removeItem(at: file) }
        for folder in createdFolders {
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? ["?"]
            if contents.isEmpty { try? FileManager.default.removeItem(at: folder) }
        }
    }
}
