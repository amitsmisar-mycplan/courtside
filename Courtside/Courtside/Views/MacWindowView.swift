import SwiftData
import SwiftUI

/// The app's first screen: the phone's games list, or on the Mac the split-view window (decision 0040).
struct RootView: View {
    var body: some View {
        if Platform.usesSplitWindow {
            MacWindowView()
        } else {
            GamesListView()
        }
    }
}

/// The Mac window: games in the sidebar, the selected game beside them. Drop videos on the sidebar to
/// import them as new games, or on a game to add parts.
struct MacWindowView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var workspace: MacWorkspace?

    var body: some View {
        if let workspace {
            MacWindowContent(workspace: workspace)
        } else {
            Color.clear.onAppear { workspace = MacWorkspace(context: modelContext) }
        }
    }
}

private struct MacWindowContent: View {
    @Bindable var workspace: MacWorkspace
    @Query(sort: \Game.recordedAt, order: .reverse) private var games: [Game]
    @Environment(\.modelContext) private var modelContext
    @State private var search = ""
    @State private var gamePendingDelete: Game?
    @State private var showSettings = false
    @State private var showingDrafts = false
    @State private var dropTargeted = false
    /// A game whose clip-making stopped part way, being finished now (decision 0017).
    @State private var finishingGame: Game?
    @State private var textEditing = TextEditingMonitor.shared

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 240, ideal: 290, max: 380)
        } detail: {
            detail
                // Its own view: one file picker per view, and the video picker is on the window.
                .exportFolderPicker(isPresented: $workspace.choosingExportFolder) { workspace.chooseExportFolder($0) }
        }
        .focusedSceneValue(\.macWorkspace, workspace)
        .focusedSceneValue(\.macMenuState, menuState)
        .fileImporter(isPresented: $workspace.showsFileImporter, allowedContentTypes: [.movie, .video],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { workspace.pickedFiles(urls) }
        }
        .fullScreenCover(isPresented: $workspace.makingRecap) {
            ReelFlowView(kind: .recap)
        }
        .fullScreenCover(isPresented: $workspace.makingReel) {
            if let game = workspace.selectedGame {
                ReelFlowView(kind: .game, game: game)
            }
        }
        .fullScreenCover(item: $finishingGame, onDismiss: finishNextGame) { game in
            ProcessingView(game: game, modelContext: modelContext, resuming: true)
        }
        .sheet(isPresented: $showingDrafts) { SavedReelsView() }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(item: $workspace.folderExport) { session in
            FolderExportSheet(session: session)
        }
        .confirmationDialog(
            "Delete this game?",
            isPresented: Binding(get: { gamePendingDelete != nil }, set: { if !$0 { gamePendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: gamePendingDelete
        ) { game in
            Button(game.clips.isEmpty ? "Delete Game" : "Delete Game and \(game.clips.count) Clips", role: .destructive) {
                workspace.delete(game)
            }
        } message: { game in
            Text("\(game.displayTitle) will be removed from \(AppInfo.name) along with \(game.hasSeveralParts ? "its videos" : "its video"), marks and clips. This frees \(Format.bytes(game.storageBytes)).")
        }
        .onChange(of: workspace.selection, initial: true) { _, item in
            workspace.show(game(for: item))
        }
        .onChange(of: workspace.imports.lastNewGame) { _, game in
            if let game, workspace.selection == nil { workspace.selection = .game(game.id) }
        }
        .onChange(of: workspace.imports.finishedCount) { workspace.refreshFreeSpace() }
        .task {
            workspace.refreshFreeSpace()
            finishNextGame()
        }
    }

    private func game(for item: MacWorkspace.SidebarItem?) -> Game? {
        guard case .game(let id) = item else { return nil }
        return games.first { $0.id == id }
    }

    private var menuState: MacMenuState {
        let session = workspace.gameSession
        let moments = session?.moments
        return MacMenuState(
            libraryHasClips: games.contains { !$0.clips.isEmpty },
            hasGame: session != nil,
            canUndoMark: session?.canUndoMark ?? false,
            canFindMoments: session?.canFindMoments ?? false,
            canMakeReel: !(session?.game.clips.isEmpty ?? true),
            canExportClips: !(session?.game.clips.isEmpty ?? true) && workspace.folderExport == nil,
            canShowReviewed: (moments?.reviewedCount ?? 0) > 0,
            showsReviewed: moments?.showsReviewed ?? false,
            isEditingText: textEditing.isEditing
        )
    }

    // MARK: Sidebar

    private var sidebar: some View {
        let shown = MacWorkspace.games(games, matching: search)
        return List(selection: $workspace.selection) {
            Section {
                ForEach(shown) { game in
                    GameRow(game: game)
                        .tag(MacWorkspace.SidebarItem.game(game.id))
                        .contextMenu {
                            Button("Delete Game…", systemImage: "trash", role: .destructive) { gamePendingDelete = game }
                        }
                        .swipeActions {
                            Button("Delete", systemImage: "trash") { gamePendingDelete = game }
                                .tint(.red)
                        }
                }
                if shown.isEmpty && !search.trimmed.isEmpty {
                    Text("No games match \"\(search.trimmed)\".")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("\(Format.bytes(games.reduce(0) { $0 + $1.storageBytes })) used · \(Format.bytes(workspace.freeBytes)) free")
            }
            Section {
                Label("Organizers", systemImage: "building.2")
                    .tag(MacWorkspace.SidebarItem.organizers)
            }
        }
        .searchable(text: $search, placement: .sidebar, prompt: "Search games")
        .navigationTitle("Games")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Import Game…", systemImage: "plus") { workspace.importGames() }
                Button("Settings", systemImage: "gearshape") { showSettings = true }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button("Saved Reels", systemImage: "film.stack") { showingDrafts = true }
                if games.contains(where: { !$0.clips.isEmpty }) {
                    Button { workspace.makingRecap = true } label: {
                        Label("Make Recap", systemImage: "film.stack").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                MacImportStatus(imports: workspace.imports, isTargeted: dropTargeted)
            }
            .padding(10)
            .background(.bar)
        }
        .dropDestination(for: URL.self) { urls, _ in
            workspace.importFiles(urls)
        } isTargeted: { dropTargeted = $0 }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        switch workspace.selection {
        case .organizers:
            NavigationStack { OrganizersView() }
        case .game:
            if let session = workspace.gameSession {
                NavigationStack {
                    MacGameDetailView(session: session, workspace: workspace)
                        .navigationDestination(for: Clip.self) { clip in
                            ClipPlayerView(clip: clip)
                        }
                }
                .id(session.game.id)
            }
        case nil:
            ContentUnavailableView {
                Label(games.isEmpty ? "No games yet" : "Choose a game", systemImage: "basketball")
            } description: {
                Text(games.isEmpty
                     ? "Drop game videos on the sidebar, or choose File > Import Game…"
                     : "Pick a game in the sidebar to watch it, mark plays and review moments.")
            }
        }
    }

    /// One game at a time; each finished screen hands over to the next when it closes.
    private func finishNextGame() {
        guard !AppEnvironment.isUnitTesting else { return }
        finishingGame = UnfinishedClips().gamesToFinish(from: games).first
    }
}

/// The bottom of the sidebar: where to drop videos, or the import under way.
private struct MacImportStatus: View {
    let imports: ImportQueue
    let isTargeted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let current = imports.current {
                Text(imports.batchCount > 1
                     ? "Importing \(imports.finishedCount + 1) of \(imports.batchCount)"
                     : "Importing")
                    .font(.subheadline.weight(.semibold))
                Text(current.filename)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack {
                    ProgressView(value: imports.progress)
                    Text("\(Int(imports.progress * 100))%")
                        .font(.caption.monospacedDigit())
                    Button("Cancel") { imports.cancel() }
                        .font(.caption)
                }
            } else {
                Label("Drop videos here to import", systemImage: "square.and.arrow.down")
                    .font(.subheadline)
                    .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.5),
                                          style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [5, 4]))
                    }
            }
            ForEach(imports.failures) { failure in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Couldn't import \(failure.filename)")
                        .font(.caption.weight(.semibold))
                    Text(failure.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !imports.failures.isEmpty {
                Button("Clear") { imports.clearFailures() }
                    .font(.caption)
            }
        }
    }
}
