import PhotosUI
import SwiftData
import SwiftUI

struct GamesListView: View {
    @Query(sort: \Game.recordedAt, order: .reverse) private var games: [Game]
    @Environment(\.modelContext) private var modelContext

    @State private var showPhotosPicker = false
    @State private var photosSelection: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var importRequest: ImportRequest?
    @State private var gamePendingDelete: Game?
    @State private var showSettings = false
    @State private var showRecording = false
    /// "Make Recap" across games (decision 0038).
    @State private var makingRecap = false
    @State private var showingDrafts = false
    @State private var pickerError: String?
    /// A game whose clip-making iOS cut off, being finished now (decision 0017).
    @State private var finishingGame: Game?

    var body: some View {
        NavigationStack {
            Group {
                if games.isEmpty {
                    ContentUnavailableView {
                        Label("No games yet", systemImage: "basketball")
                    } description: {
                        Text(Platform.canRecord
                             ? "Record a game or import one you've already filmed, tap whenever something good happens, and get your kid's clips."
                             : "Import a game you've filmed, mark whenever something good happens, and get your kid's clips.")
                    } actions: {
                        if Platform.canRecord {
                            Button("Record a Game", systemImage: "video") { showRecording = true }
                                .buttonStyle(.borderedProminent)
                        }
                        importMenu {
                            Label("Import a Video", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    gameList
                }
            }
            .navigationTitle("Games")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Saved Reels", systemImage: "film.stack") { showingDrafts = true }
                }
                if games.contains(where: { !$0.clips.isEmpty }) {
                    ToolbarItem(placement: .topBarLeading) {
                        // Text, not an icon: the toolbar would show a label as its icon alone.
                        Button { makingRecap = true } label: { Text("Make Recap") }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                // The empty state has its own buttons.
                if !games.isEmpty {
                    addGameButton
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }
            }
            .navigationDestination(for: Game.self) { game in
                GameDetailView(game: game)
            }
        }
        .photosPicker(
            isPresented: $showPhotosPicker,
            selection: $photosSelection,
            matching: .videos,
            preferredItemEncoding: .current
        )
        .onChange(of: photosSelection) { _, item in
            guard let item else { return }
            photosSelection = nil
            importRequest = ImportRequest(source: .photos(item))
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.movie, .video]) { result in
            switch result {
            case .success(let url): importRequest = ImportRequest(source: .file(url))
            case .failure(let error): pickerError = error.localizedDescription
            }
        }
        .sheet(item: $importRequest) { request in
            ImportFlowView(request: request, modelContext: modelContext)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingDrafts) { SavedReelsView() }
        .fullScreenCover(isPresented: $makingRecap) {
            ReelFlowView(kind: .recap)
        }
        .fullScreenCover(isPresented: $showRecording) {
            RecordingView(modelContext: modelContext)
        }
        .fullScreenCover(item: $finishingGame, onDismiss: finishNextGame) { game in
            ProcessingView(game: game, modelContext: modelContext, resuming: true)
        }
        .task { finishNextGame() }
        .confirmationDialog(
            "Delete this game?",
            isPresented: Binding(get: { gamePendingDelete != nil }, set: { if !$0 { gamePendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: gamePendingDelete
        ) { game in
            Button(deleteTitle(clipCount: game.clips.count), role: .destructive) {
                StorageManager.deleteGame(game, in: modelContext)
            }
        } message: { game in
            Text("\(game.displayTitle) will be removed from \(AppInfo.name) along with \(game.hasSeveralParts ? "its videos" : "its video"), marks and clips. This frees \(Format.bytes(game.storageBytes)).")
        }
        .alert("Couldn't open file", isPresented: Binding(get: { pickerError != nil }, set: { if !$0 { pickerError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(pickerError ?? "")
        }
    }

    private var gameList: some View {
        List {
            Section {
                ForEach(games) { game in
                    NavigationLink(value: game) {
                        GameRow(game: game)
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash") { gamePendingDelete = game }
                            .tint(.red)
                    }
                }
            } header: {
                Text("\(Format.bytes(games.reduce(0) { $0 + $1.storageBytes })) used")
            }
        }
    }

    /// One game at a time; each finished screen hands over to the next when it closes.
    private func finishNextGame() {
        guard !AppEnvironment.isUnitTesting else { return }
        finishingGame = UnfinishedClips().gamesToFinish(from: games).first
    }

    private func deleteTitle(clipCount: Int) -> String {
        switch clipCount {
        case 0: "Delete Game"
        case 1: "Delete Game and 1 Clip"
        default: "Delete Game and \(clipCount) Clips"
        }
    }

    private func importMenu(@ViewBuilder label: () -> some View) -> some View {
        Menu {
            Button("Import from Photos", systemImage: "photo.on.rectangle") { showPhotosPicker = true }
            Button("Import from Files", systemImage: "folder") { showFileImporter = true }
        } label: {
            label()
        }
    }

    private var addGameButton: some View {
        Menu {
            Button("Import from Photos", systemImage: "photo.on.rectangle") { showPhotosPicker = true }
            Button("Import from Files", systemImage: "folder") { showFileImporter = true }
            if Platform.canRecord {
                Button("Record Game", systemImage: "video") { showRecording = true }
            }
        } label: {
            Label("Add Game", systemImage: "plus")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
        }
    }
}

struct GameRow: View {
    let game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(game.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if let result = game.result {
                    Text(result.rawValue)
                        .font(.caption.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.secondary.opacity(0.12), in: Capsule())
                        .accessibilityLabel(result.title)
                }
                if let score = game.scoreText {
                    Text(score)
                        .font(.headline.monospacedDigit())
                }
                SourceBadge(source: game.source)
            }
            Text(game.listSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(spacing: 12) {
                Label("\(game.clips.count)", systemImage: "film.stack")
                Label(Format.duration(game.durationSeconds), systemImage: "clock")
                Label(Format.bytes(game.storageBytes), systemImage: "internaldrive")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct SourceBadge: View {
    let source: GameSource

    var body: some View {
        Text(source.displayName)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
    }
}
