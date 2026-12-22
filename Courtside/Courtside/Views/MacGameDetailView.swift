import SwiftData
import SwiftUI

/// A game in the Mac window (decision 0040): the player, marked in place with M or the Mark button, its
/// moments beside it, then its parts and clips. Drop videos here to add them as parts. The header stays
/// put above the scrolling page, so nothing slides under the window's title bar (decision 0041).
struct MacGameDetailView: View {
    let session: MacGameSession
    let workspace: MacWorkspace
    @Environment(\.modelContext) private var modelContext
    @State private var isEditing = false
    @State private var showProcessing = false
    @State private var dropTargeted = false
    /// Picking clips for Export Selected (decision 0041).
    @State private var selectingClips = false

    private var game: Game { session.game }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.systemBackground))
            Divider()
            page
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .overlay(alignment: .top) {
                        Text("Drop to add as Part \(game.nextPartIndex + 1)")
                            .font(.headline)
                            .padding(10)
                            .background(.regularMaterial, in: Capsule())
                            .padding(.top, 12)
                    }
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            workspace.importFiles(urls, addingTo: game)
        } isTargeted: { dropTargeted = $0 }
        // The title is the header's; the bar keeps it only for the clip screen's Back button.
        .navigationTitle(game.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text(verbatim: "") }
        }
        .sheet(isPresented: $isEditing) {
            GameInfoEditor(game: game, modelContext: modelContext)
        }
        .fullScreenCover(isPresented: $showProcessing) {
            ProcessingView(game: game, modelContext: modelContext)
        }
        // A clip opened from the list plays on its own; the game waits.
        .onDisappear { session.pause() }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    MacPlayerPanel(session: session)
                        .frame(maxWidth: .infinity)
                    if let moments = session.moments {
                        MacMomentsPanel(session: session, moments: moments)
                            .frame(width: 300)
                    }
                }
                if !game.parts.isEmpty {
                    parts
                }
                clips
            }
            .padding(20)
        }
    }

    /// Title and score, then when and how big; the game's actions on the right, icons only when the
    /// window is too narrow for their names.
    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(game.displayTitle)
                        .font(.title2.weight(.bold))
                        .lineLimit(1)
                    if let score = game.scoreText {
                        Text(score)
                            .font(.title3.monospacedDigit())
                    }
                }
                Text(stats)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                actions.labelStyle(.titleAndIcon)
                actions.labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
        }
    }

    /// "Dec 8, 2026 · 28:55 · 43 marks · 10.27 GB · 561.2 GB free on this Mac"
    private var stats: String {
        [
            game.listSubtitle,
            Format.duration(game.durationSeconds),
            game.marks.count == 1 ? "1 mark" : "\(game.marks.count) marks",
            Format.bytes(game.storageBytes),
            "\(Format.bytes(workspace.freeBytes)) free on this Mac",
        ].joined(separator: " · ")
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Find Moments", systemImage: "waveform") { session.findMoments() }
                .disabled(!session.canFindMoments)
            Button("Make Reel", systemImage: "film.stack") { workspace.makingReel = true }
                .disabled(game.clips.isEmpty)
            Button("Add Video…", systemImage: "plus.rectangle.on.rectangle") { workspace.importGames(addingTo: game) }
            Button("Edit", systemImage: "pencil") { isEditing = true }
        }
        .fixedSize()
    }

    /// One chip per video; the one playing is highlighted.
    private var parts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(game.parts.count == 1 ? "1 Part" : "\(game.parts.count) Parts")
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(game.orderedParts) { part in
                        let isCurrent = part === session.part
                        VStack(alignment: .leading, spacing: 6) {
                            Button {
                                session.select(part)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(part.title) · \(Format.duration(part.durationSeconds))")
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                    Text(part.isVideoAvailable
                                         ? "\(part.marks.count) marks · \(Format.bytes(part.videoFileSize))"
                                         : "Video deleted")
                                        .font(.caption)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(isCurrent ? Color.accentColor.opacity(0.18) : Color(.secondarySystemFill),
                                            in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .disabled(!part.isVideoAvailable)
                            if part.isVideoAvailable {
                                DeletePartVideoButton(part: part) { try session.deleteVideo(of: part) }
                                    .disabled(session.moments?.finder.phase == .running)
                            }
                        }
                    }
                }
            }
        }
    }

    private var clips: some View {
        let clips = game.sortedClips
        let pending = game.extractableMarks.count
        let picked = clips.filter { session.selectedClipIDs.contains($0.id) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(clips.count == 1 ? "1 Clip" : "\(clips.count) Clips")
                    .font(.headline)
                if selectingClips {
                    Text("\(picked.count) selected")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !clips.isEmpty {
                    if selectingClips {
                        Button("Export \(picked.count == 1 ? "1 Clip" : "\(picked.count) Clips")…", systemImage: "folder.badge.plus") {
                            workspace.exportClips(picked)
                        }
                        .disabled(picked.isEmpty)
                        Button("Done") {
                            selectingClips = false
                            session.selectedClipIDs = []
                        }
                    } else {
                        Button("Select") { selectingClips = true }
                        Button("Export All…", systemImage: "folder.badge.plus") { workspace.exportClips(clips) }
                    }
                }
                if pending > 0 {
                    Button("Make \(pending) \(pending == 1 ? "Clip" : "Clips")", systemImage: "scissors") {
                        session.pause()
                        showProcessing = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            if clips.isEmpty {
                Text("Press M (or Mark) whenever something good happens, then Make Clips.")
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], alignment: .leading, spacing: 8) {
                    ForEach(clips) { clip in
                        clipCell(clip)
                            .contextMenu {
                                Button("Export to Folder…", systemImage: "folder.badge.plus") { workspace.exportClips([clip]) }
                            }
                    }
                }
            }
        }
        .buttonStyle(.bordered)
    }

    /// Opens the clip, or while selecting, picks it.
    @ViewBuilder
    private func clipCell(_ clip: Clip) -> some View {
        if selectingClips {
            let isPicked = session.selectedClipIDs.contains(clip.id)
            Button {
                session.toggleSelection(clip)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isPicked ? Color.accentColor : Color.secondary)
                    ClipRow(clip: clip, showsPart: game.hasSeveralParts)
                }
                .contentShape(Rectangle())
                .padding(4)
                .background(isPicked ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isPicked ? .isSelected : [])
        } else {
            NavigationLink(value: clip) {
                ClipRow(clip: clip, showsPart: game.hasSeveralParts)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// The detail player: video, transport, Mark, and a timeline of marks and moments.
private struct MacPlayerPanel: View {
    let session: MacGameSession
    @State private var flash = false

    var body: some View {
        VStack(spacing: 10) {
            if let marking = session.marking {
                ZStack {
                    PlayerSurface(player: marking.player)
                    if marking.playbackFailed {
                        Text("This video can't be played.")
                            .foregroundStyle(.white)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.yellow, lineWidth: flash ? 6 : 0)
                }
                .contentShape(Rectangle())
                .onTapGesture { session.togglePlayback() }

                MacTimeline(marking: marking, moments: session.moments?.moments ?? []) { moment in
                    session.watch(moment)
                }

                transport(marking)
            } else {
                ContentUnavailableView("No video", systemImage: "video.slash",
                                       description: Text("This game's videos were deleted. Its clips are kept."))
                    .aspectRatio(16 / 9, contentMode: .fit)
            }
        }
    }

    private func transport(_ marking: MarkingSession) -> some View {
        HStack(spacing: 8) {
            Button("Back 5 Seconds", systemImage: "gobackward.5") { session.perform(.back5) }
                .macShortcut(.back5)
            Button("Back 1 Second", systemImage: "chevron.left") { session.perform(.back1) }
                .macShortcut(.back1)
            Button(marking.isPlaying ? "Pause" : "Play", systemImage: marking.isPlaying ? "pause.fill" : "play.fill") {
                session.perform(.playPause)
            }
            .macShortcut(.playPause)
            Button("Forward 1 Second", systemImage: "chevron.right") { session.perform(.forward1) }
                .macShortcut(.forward1)
            Button("Forward 5 Seconds", systemImage: "goforward.5") { session.perform(.forward5) }
                .macShortcut(.forward5)
            Text("\(Format.duration(marking.currentTime)) / \(Format.duration(marking.duration))")
                .font(.callout.monospacedDigit())
                .padding(.leading, 6)
            Button("\(marking.speed.formatted())×") { marking.cycleSpeed() }
                .font(.callout.monospacedDigit())
            Spacer()
            Button("Undo Mark", systemImage: "arrow.uturn.backward") { session.undoMark() }
                .disabled(!session.canUndoMark)
            Button {
                mark()
            } label: {
                Label(marking.markCount > 0 ? "Mark (\(marking.markCount))" : "Mark", systemImage: "flag.fill")
            }
            .buttonStyle(.borderedProminent)
            .macShortcut(.mark)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
    }

    private func mark() {
        guard session.mark() else { return }
        withAnimation(.easeOut(duration: 0.1)) { flash = true }
        withAnimation(.easeIn(duration: 0.4).delay(0.15)) { flash = false }
    }
}

/// Scrub bar with this part's marks (yellow) and moments (dots: pending, added, dismissed).
private struct MacTimeline: View {
    let marking: MarkingSession
    let moments: [SuggestedMoment]
    let watch: (SuggestedMoment) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let duration = max(marking.duration, 0.001)
            let x = { (seconds: Double) in width * min(max(seconds / duration, 0), 1) }
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill)).frame(height: 6)
                Capsule().fill(Color.accentColor).frame(width: x(marking.currentTime), height: 6)
                ForEach(marking.ticks) { tick in
                    Capsule()
                        .fill(.yellow)
                        .frame(width: 3, height: 18)
                        .offset(x: x(tick.offset) - 1.5)
                        .allowsHitTesting(false)
                }
                ForEach(moments) { moment in
                    Circle()
                        .fill(color(for: moment))
                        .frame(width: 9, height: 9)
                        .frame(width: 18, height: 26)
                        .contentShape(Rectangle())
                        .onTapGesture { watch(moment) }
                        .offset(x: x(moment.seconds) - 9, y: -13)
                }
                Circle()
                    .fill(.white)
                    .shadow(radius: 1)
                    .frame(width: 14, height: 14)
                    .offset(x: x(marking.currentTime) - 7)
                    .allowsHitTesting(false)
            }
            .frame(height: 44, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in marking.scrub(to: duration * min(max(value.location.x / width, 0), 1)) }
                    .onEnded { value in marking.seek(to: duration * min(max(value.location.x / width, 0), 1)) }
            )
        }
        .frame(height: 44)
    }

    private func color(for moment: SuggestedMoment) -> Color {
        switch moment.status {
        case .pending: .accentColor
        case .accepted: .green
        case .dismissed: .secondary.opacity(0.5)
        }
    }
}

/// The part's Find Moments review in a panel (decision 0029): the phone's rows, Accept and Dismiss
/// (A and D for the selected one), Scan Again, Show Reviewed. Decided moments fade out of the list.
/// A card with its own edge and full-strength text, its title row apart from what's under it (decision 0041).
private struct MacMomentsPanel: View {
    let session: MacGameSession
    @Bindable var moments: MomentReviewSession
    @State private var confirmingScanAgain = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                if moments.canScanAgain || moments.reviewedCount > 0 {
                    Menu {
                        Picker("Review order", selection: $moments.order) {
                            ForEach(MomentReviewSession.Order.allCases) { Text($0.rawValue).tag($0) }
                        }
                        if moments.reviewedCount > 0 {
                            Toggle("Show Reviewed", isOn: $moments.showsReviewed.animation())
                        }
                        if moments.canScanAgain {
                            Button("Scan Again", systemImage: "arrow.clockwise") { confirmingScanAgain = true }
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                            .labelStyle(.iconOnly)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                }
            }
            Divider()
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(minHeight: 260, alignment: .top)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color(.separator), lineWidth: 1)
        }
        .background {
            // A and D decide on the selected moment; the buttons themselves are in its row.
            Button("Accept Selected Moment") { decide(.acceptMoment) }
                .macShortcut(.acceptMoment)
                .disabled(moments.selected?.status != .pending)
                .opacity(0)
                .accessibilityHidden(true)
            Button("Dismiss Selected Moment") { decide(.dismissMoment) }
                .macShortcut(.dismissMoment)
                .disabled(moments.selected?.status != .pending)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .alert("Scan again?", isPresented: $confirmingScanAgain) {
            Button("Scan Again") { moments.scanAgain() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Suggestions you haven't reviewed will be replaced. Your marks and dismissed ones are kept.")
        }
    }

    private var title: String {
        guard moments.hasResults else { return "Moments" }
        return moments.pendingCount > 0 ? "Moments (\(moments.pendingCount))" : "Moments"
    }

    @ViewBuilder
    private var content: some View {
        switch moments.finder.phase {
        case .running, .interrupted:
            VStack(alignment: .leading, spacing: 8) {
                Text(moments.finder.activityTitle)
                    .font(.subheadline.weight(.semibold))
                ProgressView(value: moments.finder.progress)
                Text(moments.finder.checkingVideo ? moments.finder.activityDetail : "\(Format.duration(moments.finder.progress * moments.part.durationSeconds)) of \(Format.duration(moments.part.durationSeconds))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Button("Stop", role: .cancel) { moments.stop() }
            }
        case .failed(let message):
            notice("Couldn't find moments", detail: message)
        case .cancelled where !moments.hasResults:
            notice("Stopped", detail: "What \(AppInfo.name) heard so far is kept. Find Moments again to pick up where it stopped.")
        default:
            if moments.hasResults {
                results
            } else {
                notice(nil, detail: "Find Moments listens to this part for cheering and applause, which usually follow a good play.")
            }
        }
    }

    private func notice(_ title: String?, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.subheadline.weight(.semibold))
            }
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Find Moments", systemImage: "waveform") { moments.find() }
                .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var results: some View {
        if moments.moments.isEmpty {
            Text("Nothing stood out in this part's sound. Mark plays yourself while you watch.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } else if moments.visibleMoments.isEmpty {
            Text(moments.acceptedCount == 0 ? "All reviewed." : "All reviewed. \(moments.acceptedCount) added as marks.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(moments.visibleMoments) { moment in
                        MomentRow(
                            moment: moment,
                            isSelected: moment.id == moments.selectedID,
                            select: { session.watch(moment) },
                            accept: { decide(moment) { session.accept(moment) } },
                            dismiss: { decide(moment) { session.dismiss(moment) } },
                            undo: { withAnimation { moments.undo(moment) } }
                        )
                        .padding(.horizontal, 6)
                        .background(moment.id == moments.selectedID ? Color.accentColor.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            .frame(maxHeight: 420)
        }
    }

    private func decide(_ shortcut: MacShortcut) {
        guard let selected = moments.selected else { return }
        decide(selected) { session.perform(shortcut) }
    }

    /// Accept or Dismiss: the row shows its new state for a moment, then fades out of the list.
    private func decide(_ moment: SuggestedMoment, _ action: () -> Void) {
        withAnimation { action() }
        Task {
            try? await Task.sleep(for: .seconds(0.8))
            withAnimation(.easeOut(duration: 0.35)) { moments.finishLeaving(moment) }
        }
    }
}
