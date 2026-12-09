import SwiftData
import SwiftUI

/// Picking clips for a reel (decision 0038): one game's clips, or for a recap every game's clips
/// grouped by game, optionally narrowed to one tournament. Tap a clip to include it.
struct ReelPickerView: View {
    enum Scope {
        case game(Game)
        case allGames
    }

    let scope: Scope
    let confirmTitle: String
    let onCancel: () -> Void
    let onPick: ([Clip]) -> Void

    @Query(sort: \Game.recordedAt) private var games: [Game]
    @State private var selection: Set<UUID>
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A recap narrowed to one tournament (the games' existing field, decision 0019); nil shows all.
    @State private var tournament: String?

    init(scope: Scope, selected: Set<UUID> = [], confirmTitle: String, onCancel: @escaping () -> Void, onPick: @escaping ([Clip]) -> Void) {
        self.scope = scope
        self.confirmTitle = confirmTitle
        self.onCancel = onCancel
        self.onPick = onPick
        _selection = State(initialValue: selected)
    }

    var body: some View {
        List {
            if case .allGames = scope, !tournaments.isEmpty {
                Section {
                    Picker("Tournament", selection: $tournament) {
                        Text("All Games").tag(String?.none)
                        ForEach(tournaments, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    .pickerStyle(.menu)
                }
            }
            ForEach(shownGames) { game in
                Section {
                    ForEach(game.sortedClips) { clip in
                        row(clip, in: game)
                    }
                } header: {
                    header(for: game)
                }
            }
            if shownGames.isEmpty {
                ContentUnavailableView("No clips yet", systemImage: "film.stack",
                                       description: Text("Mark plays in a game to make clips, then put them in a reel."))
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(isRecap ? "Pick Clips for Recap" : "Pick Clips for Reel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(confirmTitle) { onPick(pickedClips) }
                    .disabled(selection.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Text(summary)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.bar)
        }
    }

    private var isRecap: Bool {
        if case .allGames = scope { true } else { false }
    }

    /// Games with clips: the one game, or every game in date order, within the tournament picked.
    private var shownGames: [Game] {
        switch scope {
        case .game(let game):
            return game.clips.isEmpty ? [] : [game]
        case .allGames:
            return games.filter { !$0.clips.isEmpty && (tournament == nil || $0.tournament?.nonEmpty == tournament) }
        }
    }

    /// Tournament names on games with clips, each once.
    private var tournaments: [String] {
        let names = games.filter { !$0.clips.isEmpty }.compactMap { $0.tournament?.nonEmpty }
        return Array(Set(names)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The picked clips that are still shown (a tournament filter hides the rest).
    private var pickedClips: [Clip] {
        shownGames.flatMap(\.sortedClips).filter { selection.contains($0.id) }
    }

    private var summary: String {
        let clips = pickedClips
        let seconds = clips.reduce(0) { $0 + $1.window.duration }
        let count = clips.count == 1 ? "1 clip" : "\(clips.count) clips"
        return clips.isEmpty ? "Tap clips to include them" : "\(count) · \(Format.duration(seconds))"
    }

    private func header(for game: Game) -> some View {
        let ids = Set(game.clips.map(\.id))
        let allPicked = ids.isSubset(of: selection)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                gameTitle(game)
                Spacer()
                selectAll(ids, allPicked: allPicked)
            }
            VStack(alignment: .leading, spacing: 4) {
                gameTitle(game)
                selectAll(ids, allPicked: allPicked)
            }
        }
        .textCase(nil)
    }

    private func gameTitle(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(game.displayTitle).font(.headline).foregroundStyle(.primary)
            Text(game.listSubtitle).font(.caption)
        }
    }

    private func selectAll(_ ids: Set<UUID>, allPicked: Bool) -> some View {
        Button(allPicked ? "Deselect All" : "Select All") {
            if allPicked { selection.subtract(ids) } else { selection.formUnion(ids) }
        }
        .font(.subheadline.weight(.semibold))
    }

    private func row(_ clip: Clip, in game: Game) -> some View {
        let isOn = selection.contains(clip.id)
        return Button {
            if isOn { selection.remove(clip.id) } else { selection.insert(clip.id) }
        } label: {
            // At the accessibility text sizes the times go under the thumbnail, at full width.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                HStack(spacing: 12) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
                    ClipThumbnailView(clip: clip)
                        .frame(width: 96)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(times(clip, in: game))
                        .font(.headline.monospacedDigit())
                    HStack(spacing: 8) {
                        Text("\(Int(clip.window.duration.rounded())) sec")
                        if clip.hasSlowMo {
                            Label("Slow Mo", systemImage: "tortoise.fill")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func times(_ clip: Clip, in game: Game) -> String {
        let range = "\(Format.duration(clip.startSeconds)) – \(Format.duration(clip.endSeconds))"
        guard game.hasSeveralParts, let part = clip.resolvedPart else { return range }
        return "\(part.title) · \(range)"
    }
}
