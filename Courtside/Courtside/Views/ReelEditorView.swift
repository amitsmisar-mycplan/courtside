import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Making a reel (decision 0038): pick clips, then arrange and export. "Make Reel" on a game's
/// clips starts with that game; "Make Recap" on the games list starts with every game.
struct ReelFlowView: View {
    let kind: ReelSession.Kind
    /// The game for a one-game reel.
    var game: Game?
    var draft: ReelDraft?
    @Query private var games: [Game]

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var session: ReelSession?
    @State private var repicking = false
    @State private var confirmingClose = false
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            if let session {
                ReelEditorView(session: session, addClips: { repicking = true }, close: close)
            } else if draft != nil {
                if let loadError {
                    ContentUnavailableView {
                        Label("Couldn't open draft", systemImage: "exclamationmark.triangle")
                    } description: { Text(loadError) } actions: {
                        Button("Try Again") { loadDraft() }
                        Button("Close") { dismiss() }
                    }
                } else { ProgressView("Opening draft…") }
            } else {
                ReelPickerView(scope: scope, confirmTitle: "Next", onCancel: close) { clips in
                    session = ReelSession(kind: kind, clips: clips, context: modelContext)
                }
            }
        }
        // Closing goes through Close (or Cancel), so the copied song is removed and a render stopped.
        .interactiveDismissDisabled(session != nil)
        .sheet(isPresented: $repicking) {
            NavigationStack {
                ReelPickerView(
                    scope: scope, selected: Set(session?.items.map(\.id) ?? []), confirmTitle: "Done",
                    onCancel: { repicking = false }
                ) { clips in
                    session?.setPicked(clips.map(ReelItem.init(clip:)))
                    repicking = false
                }
            }
        }
        .task { if draft != nil && session == nil { loadDraft() } }
        .confirmationDialog("Save this reel before closing?", isPresented: $confirmingClose, titleVisibility: .visible) {
            Button("Save Draft") { if session?.saveDraft() == true { finishClosing() } }
            Button("Discard Changes", role: .destructive) { finishClosing() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Save to continue later. Discard leaves any previously saved draft unchanged.")
        }
        .onDisappear { session?.close() }
    }

    private var scope: ReelPickerView.Scope {
        if kind == .game, let game = game ?? games.first(where: { $0.id == draft?.state.gameID }) {
            .game(game)
        } else { .allGames }
    }

    private func loadDraft() {
        guard let draft else { return }
        do {
            session = try ReelSession.resume(draft: draft, context: modelContext)
            loadError = nil
        } catch { loadError = error.localizedDescription }
    }

    private func close() {
        if session?.hasUnsavedDraftChanges == true { confirmingClose = true }
        else { finishClosing() }
    }

    private func finishClosing() {
        session?.close()
        dismiss()
    }
}

/// The reel's clips, in order, and its options; then the progress and the result.
struct ReelEditorView: View {
    @Bindable var session: ReelSession
    let addClips: () -> Void
    let close: () -> Void

    @State private var importingMusic = false
    @State private var choosingFolder = false

    var body: some View {
        content
            .navigationTitle(noun.capitalized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if !session.isBusy {
                        Button(session.hasSavedDraft && !session.hasUnsavedDraftChanges ? "Saved" : "Save Draft") {
                            session.saveDraft()
                        }
                        .disabled(!session.hasUnsavedDraftChanges)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    if session.isBusy {
                        Button("Cancel") { session.cancel() }
                            .disabled(session.phase == .saving || session.phase == .sharing)
                    } else {
                        Button("Close", action: close)
                    }
                }
            }
            .alert("Couldn't save draft", isPresented: Binding(
                get: { session.draftError != nil }, set: { if !$0 { session.draftError = nil } })
            ) { Button("OK", role: .cancel) { session.draftError = nil } }
              message: { Text(session.draftError ?? "") }
            .fileImporter(isPresented: $importingMusic, allowedContentTypes: [.audio]) { result in
                if case .success(let url) = result { session.importMusic(from: url) }
            }
            .background {
                // Its own view: one file picker per view, and the music picker is above.
                Color.clear.exportFolderPicker(isPresented: $choosingFolder) { session.chooseFolder($0) }
            }
            .onAppear {
                if Platform.exportsToFolder { session.refreshFolder() }
            }
    }

    private var noun: String { session.kind == .recap ? "recap" : "reel" }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .editing:
            editor
        case .findingAction(let clip, let count, let progress):
            progressView(title: "Finding the action… clip \(clip) of \(count)", value: progress, startedAt: nil)
        case .exporting:
            progressView(title: "Making \(session.format == .tall ? "vertical " : "")\(noun)…", value: session.progress,
                         startedAt: session.renderStartedAt)
        case .saving:
            ProgressView(Platform.exportsToFolder ? "Copying to the export folder…" : "Saving to Photos…").frame(maxHeight: .infinity)
        case .sharing:
            ProgressView("Sharing…").frame(maxHeight: .infinity)
        case .saved:
            result {
                ContentUnavailableView {
                    Label("Saved to Photos", systemImage: "checkmark.circle.fill")
                } description: {
                    Text("Your \(noun) is in your camera roll, ready to post.")
                } actions: {
                    Button("Done", action: close).buttonStyle(.borderedProminent)
                    Button("Back to \(noun.capitalized)") { session.dismissResult() }
                }
            }
        case .exported(let file):
            result {
                ContentUnavailableView {
                    Label("Exported to Folder", systemImage: "checkmark.circle.fill")
                } description: {
                    Text("Your \(noun) is in \(ExportFolder.displayPath(of: file.deletingLastPathComponent())) as \"\(file.lastPathComponent)\".")
                } actions: {
                    Button("Show in Finder", systemImage: "folder") { ExportFolder.open(file.deletingLastPathComponent()) }
                        .buttonStyle(.borderedProminent)
                    Button("Done", action: close)
                    Button("Back to \(noun.capitalized)") { session.dismissResult() }
                }
            }
        case .denied:
            result {
                ContentUnavailableView {
                    Label("\(AppInfo.name) can't save to Photos", systemImage: "photo.badge.exclamationmark")
                } description: {
                    Text("Photos access is turned off for \(AppInfo.name). Turn it on in Settings to save videos.")
                } actions: {
                    if let url = PhotoLibraryService.settingsURL {
                        Link("Open Settings", destination: url).buttonStyle(.borderedProminent)
                    }
                    Button("Back to \(noun.capitalized)") { session.dismissResult() }
                }
            }
        case .failed(let message):
            result {
                ContentUnavailableView {
                    Label("Couldn't make the \(noun)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Back to \(noun.capitalized)") { session.dismissResult() }
                }
            }
        }
    }

    // MARK: Editing

    private var editor: some View {
        List {
            if let notice = session.draftNotice {
                Section { Label(notice, systemImage: "exclamationmark.triangle").font(.subheadline) }
            }
            if !session.skipped.isEmpty {
                Section { skippedNotice }
            }
            Section {
                Toggle("Opening title", isOn: $session.showsTitle)
                if session.showsTitle {
                    TextField("Title", text: $session.title)
                }
            } footer: {
                Text("Shown for 1.5 seconds at the start, styled like the end card.")
            }
            clipsSection
            Section {
                Picker("Format", selection: $session.format) {
                    ForEach(ReelFormat.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if session.format == .tall {
                    Picker("Zoom", selection: $session.zoom) {
                        ForEach(FramingPreset.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                }
                Toggle("Game label on each clip", isOn: $session.showsLabels)
                endCardPicker
            } footer: {
                Text(session.format == .tall
                     ? "For Instagram and TikTok. Landscape clips follow the action at \(session.zoom.title) framing. Lower-resolution clips may use a wider view."
                     : "For YouTube and websites. Each clip is shown whole.")
            }
            Section {
                soundPicker
                if let name = session.musicName {
                    Label(name, systemImage: "music.note")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Music")
            } footer: {
                Text(session.sound == .music
                     ? "Plays quietly under the clips' sound and fades out at the end. Only add music you have the rights to use."
                     : "Only add music you have the rights to use.")
            }
            Section {
                LabeledContent("Length", value: Format.duration(session.totalLength))
                    .monospacedDigit()
                if session.isLong {
                    Label("Longer than \(Int(session.lengthWarningLimit)) seconds. Shorter \(noun)s get watched to the end more often.",
                          systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }
        }
        .safeAreaInset(edge: .bottom) { exportButtons }
    }

    private var clipsSection: some View {
        Section {
            ForEach(session.items) { item in
                ReelItemRow(item: item, showsGame: session.kind == .recap, session: session)
            }
            .onMove { session.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { session.remove(atOffsets: $0) }
            Button("Add or Remove Clips", systemImage: "plus.circle", action: addClips)
        } header: {
            Text(session.items.count == 1 ? "1 Clip" : "\(session.items.count) Clips")
        } footer: {
            Text("Touch and hold a clip, then drag to reorder. Swipe left to remove.")
        }
    }

    private var endCardPicker: some View {
        Picker("End card", selection: Binding(get: { session.endCardChoice }, set: { session.chooseEndCard($0) })) {
            ForEach(session.endCardOptions) { Text($0.title).tag($0.choice) }
        }
        .pickerStyle(.menu)
    }

    private var soundPicker: some View {
        Picker("Sound", selection: Binding(
            get: { session.sound },
            set: { $0 == .music ? (importingMusic = true) : session.setSound($0) }
        )) {
            ForEach(ReelSession.Sound.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.menu)
    }

    private var skippedNotice: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("\(session.skipped.count == 1 ? "1 clip was" : "\(session.skipped.count) clips were") left out",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.orange)
            Text("No longer on this phone: \(session.skipped.joined(separator: ", ")).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var exportButtons: some View {
        if Platform.exportsToFolder {
            folderButtons
        } else {
            phoneButtons
        }
    }

    /// Mac: the export folder and Export to Folder (decision 0041).
    private var folderButtons: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch session.folderStatus {
            case .ready(let url)?:
                HStack {
                    Label(ExportFolder.displayPath(of: url), systemImage: "folder")
                        .font(.subheadline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Change…") { choosingFolder = true }
                        .font(.subheadline)
                }
                Button { session.exportToFolder() } label: {
                    Label("Export to Folder", systemImage: "folder.badge.plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!session.canExport)
            case .needsChoice(let problem)?:
                Text(ExportFolderCopy.prompt(for: problem))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Button { choosingFolder = true } label: {
                    Label("Choose Export Folder…", systemImage: "folder").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            case nil:
                EmptyView()
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var phoneButtons: some View {
        ViewThatFits(in: .horizontal) {
            // Side by side only while both titles fit on one line; stacked, they may wrap.
            HStack(spacing: 12) { saveButton(lines: 1); shareButton(lines: 1).fixedSize() }
            VStack(spacing: 8) { saveButton(lines: nil); shareButton(lines: nil) }
        }
        // Pinned over the list: capped, so at the largest text it doesn't take half the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func saveButton(lines: Int?) -> some View {
        Button { session.save() } label: {
            Label("Save to Photos", systemImage: "square.and.arrow.down").lineLimit(lines).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!session.canExport)
    }

    private func shareButton(lines: Int?) -> some View {
        Button { session.share() } label: {
            Label("Share", systemImage: "square.and.arrow.up").lineLimit(lines).frame(maxWidth: lines == nil ? .infinity : nil)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(!session.canExport)
    }

    // MARK: Progress and result

    private func progressView(title: String, value: Double, startedAt: Date?) -> some View {
        let body = VStack(spacing: 14) {
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: value)
            Text("\(Int(value * 100))%").monospacedDigit().foregroundStyle(.secondary)
            if let startedAt {
                Text("Elapsed \(Text(startedAt, style: .timer))").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding()
        return ViewThatFits(in: .vertical) {
            body.frame(maxHeight: .infinity)
            ScrollView { body }
        }
    }

    private func result(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                content()
                if !session.skipped.isEmpty { skippedNotice.padding(.horizontal) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical)
        }
    }
}

/// A clip in the reel: thumbnail, where it's from, its length, slow mo, and remove.
private struct ReelItemRow: View {
    let item: ReelItem
    let showsGame: Bool
    let session: ReelSession
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility text sizes the details go under the thumbnail, at full width.
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    thumbnail
                    Spacer(minLength: 0)
                    removeButton
                }
                details
            }
            .padding(.vertical, 2)
        } else {
            HStack(spacing: 12) {
                thumbnail
                details
                Spacer(minLength: 0)
                removeButton
            }
            .padding(.vertical, 2)
        }
    }

    private var thumbnail: some View {
        ClipThumbnailView(id: item.clipID, url: StorageManager.clipURL(filename: item.clipFilename), duration: item.duration)
            .frame(width: 88)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsGame {
                Text(item.gameTitle).font(.subheadline.weight(.semibold))
            }
            Text("\(item.position) · \(Int(item.length.rounded())) sec")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            if item.hasSlowMo {
                Toggle(isOn: Binding(get: { item.usesSlowMo }, set: { session.setSlowMo($0, for: item.id) })) {
                    Label("Slow mo", systemImage: "tortoise.fill").font(.subheadline)
                }
            }
        }
    }

    private var removeButton: some View {
        Button {
            session.remove(item.id)
        } label: {
            Image(systemName: "minus.circle.fill")
                .font(.title3)
                .foregroundStyle(.red)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Remove clip")
    }
}
