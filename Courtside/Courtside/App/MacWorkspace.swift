import SwiftData
import SwiftUI

/// The Mac window's state (decision 0040): what the sidebar has selected, the selected game's player and
/// moments, imports in progress and the free disk space. The window and its menus send intents here.
@MainActor @Observable
final class MacWorkspace {
    enum SidebarItem: Hashable {
        case game(UUID)
        case organizers
    }

    var selection: SidebarItem?
    private(set) var gameSession: MacGameSession?
    let imports: ImportQueue
    /// File > Import Game… and a game's Add Video…: the picker, and the game its videos join (nil: new games).
    var showsFileImporter = false
    private(set) var fileImportTarget: Game?
    var makingRecap = false
    var makingReel = false
    private(set) var freeBytes: Int64 = 0
    /// Clips being exported to the export folder (decision 0041).
    var folderExport: FolderExportSession?
    /// File > Choose Export Folder…
    var choosingExportFolder = false

    @ObservationIgnored private let context: ModelContext

    init(context: ModelContext, imports: ImportQueue? = nil) {
        self.context = context
        self.imports = imports ?? ImportQueue(context: context)
    }

    var selectedGame: Game? { gameSession?.game }

    /// Shows `game` in the detail, starting its first part; nil closes the player.
    func show(_ game: Game?) {
        guard game?.id != gameSession?.game.id else { return }
        gameSession?.tearDown()
        gameSession = game.map { MacGameSession(game: $0, context: context) }
    }

    func importGames(addingTo game: Game? = nil) {
        fileImportTarget = game
        showsFileImporter = true
    }

    /// Picked or dropped files. Onto a game each becomes its next part; elsewhere each a new game.
    @discardableResult
    func importFiles(_ urls: [URL], addingTo game: Game? = nil) -> Bool {
        imports.enqueue(urls, addingTo: game) > 0
    }

    func pickedFiles(_ urls: [URL]) {
        importFiles(urls, addingTo: fileImportTarget)
        fileImportTarget = nil
    }

    /// Closes the player first, so nothing is reading the video while it's removed.
    func delete(_ game: Game) {
        if gameSession?.game.id == game.id {
            show(nil)
            selection = nil
        }
        StorageManager.deleteGame(game, in: context)
        refreshFreeSpace()
    }

    // MARK: Export to Folder (decision 0041)

    /// File > Export Clips…: the selected game's picked clips, or all of them.
    func exportClips() {
        guard let session = gameSession else { return }
        exportClips(session.clipsToExport)
    }

    func exportClips(_ clips: [Clip]) {
        guard !clips.isEmpty, folderExport == nil else { return }
        gameSession?.pause()
        folderExport = FolderExportSession(clips: clips, context: context)
    }

    func chooseExportFolder(_ url: URL) {
        try? ExportFolder().choose(url)
    }

    func refreshFreeSpace() {
        freeBytes = StorageManager.availableCapacity()
    }

    /// The sidebar's search: opponent, team, tournament, notes or date, ignoring case.
    static func games(_ games: [Game], matching search: String) -> [Game] {
        let query = search.trimmed
        guard !query.isEmpty else { return games }
        return games.filter { game in
            [game.displayTitle, game.listSubtitle, game.opponent, game.tournament, game.team, game.notes]
                .compactMap { $0 }
                .contains { $0.localizedStandardContains(query) }
        }
    }
}

/// What the menus need to know to enable their items, published by the window as a value so the menu bar
/// refreshes with it.
struct MacMenuState: Equatable {
    var libraryHasClips = false
    var hasGame = false
    var canUndoMark = false
    var canFindMoments = false
    var canMakeReel = false
    var canExportClips = false
    var canShowReviewed = false
    var showsReviewed = false
    var isEditingText = false
}

extension FocusedValues {
    @Entry var macWorkspace: MacWorkspace?
    @Entry var macMenuState: MacMenuState?
}

/// File, Edit, Game and View items for the Mac window (decision 0040). Disabled when they don't apply.
struct MacCommands: Commands {
    @FocusedValue(\.macWorkspace) private var workspace
    @FocusedValue(\.macMenuState) private var state

    var body: some Commands {
        // The phone's menus stay as they are; these exist only in the Mac's menu bar.
        if Platform.usesSplitWindow {
            macMenus(state ?? MacMenuState())
        }
    }

    @CommandsBuilder
    private func macMenus(_ state: MacMenuState) -> some Commands {
        // A single window: Import replaces New Window.
        CommandGroup(replacing: .newItem) {
            Button("Import Game…") { workspace?.importGames() }
                .keyboardShortcut(MacShortcut.importGame.key, modifiers: MacShortcut.importGame.modifiers)
                .disabled(workspace == nil)
            Button("New Recap") { workspace?.makingRecap = true }
                .disabled(!state.libraryHasClips)
        }
        CommandGroup(after: .newItem) {
            Divider()
            Button("Export Clips…") { workspace?.exportClips() }
                .disabled(!state.canExportClips)
            Button("Choose Export Folder…") { workspace?.choosingExportFolder = true }
                .disabled(workspace == nil)
        }
        // Command-I is Import, not Italic; nothing here formats text.
        CommandGroup(replacing: .textFormatting) {}
        // One Command-Z: typing is undone while a text field is being edited, otherwise the last mark.
        CommandGroup(replacing: .undoRedo) {
            if state.isEditingText {
                Button("Undo Typing") { TextEditingMonitor.shared.undoTyping() }
                    .keyboardShortcut(MacShortcut.undoMark.key, modifiers: MacShortcut.undoMark.modifiers)
            } else {
                Button("Undo Mark") { workspace?.gameSession?.undoMark() }
                    .keyboardShortcut(MacShortcut.undoMark.key, modifiers: MacShortcut.undoMark.modifiers)
                    .disabled(!state.canUndoMark)
            }
        }
        CommandMenu("Game") {
            Button("Find Moments") { workspace?.gameSession?.findMoments() }
                .disabled(!state.canFindMoments)
            Button("Make Reel") { workspace?.makingReel = true }
                .disabled(!state.canMakeReel)
        }
        CommandGroup(before: .toolbar) {
            Button(state.showsReviewed ? "Hide Reviewed" : "Show Reviewed") {
                withAnimation { workspace?.gameSession?.moments?.showsReviewed.toggle() }
            }
            .disabled(!state.canShowReviewed)
        }
    }
}
