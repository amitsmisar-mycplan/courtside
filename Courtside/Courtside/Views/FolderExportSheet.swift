import SwiftUI

/// Mac: exporting clips into the export folder (decisions 0041 and 0042). Where they'll go, in which
/// format and what they'll carry, then progress with Cancel, then a confirmation with Show in Finder.
struct FolderExportSheet: View {
    let session: FolderExportSession
    @Environment(\.dismiss) private var dismiss
    @State private var choosingFolder = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                content
            }
            .padding(24)
            .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if session.isBusy {
                        Button("Cancel") { session.cancel() }
                    } else {
                        Button(session.phase == .finished ? "Done" : "Close") { dismiss() }
                    }
                }
            }
        }
        .interactiveDismissDisabled(session.isBusy)
        .exportFolderPicker(isPresented: $choosingFolder) { session.chooseFolder($0) }
        .onDisappear { session.cancel() }
    }

    private var count: Int { session.items.count }
    private var noun: String { count == 1 ? "1 Clip" : "\(count) Clips" }
    private var title: String { "Export \(noun)" }
    private var files: Int { session.fileCount }
    private var fileNoun: String { files == 1 ? "1 file" : "\(files) files" }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .ready:
            ready
        case .findingAction(let clip, let total, let progress):
            VStack(spacing: 12) {
                Text(total == 1 ? "Finding the action…" : "Finding the action… clip \(clip) of \(total)")
                    .font(.headline)
                ProgressView(value: progress)
                Text("Clips without aim points are scanned once, so Vertical can follow the play. The scan is kept for next time.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .exporting:
            VStack(spacing: 12) {
                Text(files == 1 ? "Making the \(fileKind(session.current)) file…" : "Making file \(session.current + 1) of \(files) (\(fileKind(session.current)))…")
                    .font(.headline)
                ProgressView(value: session.progress)
                Text("\(Int(session.progress * 100))%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text("Cancel removes anything already copied, so the folder is left as it was.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .finished:
            VStack(spacing: 12) {
                Label(files == 1 ? "Exported 1 file" : "Exported \(files) files", systemImage: "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
                if !session.centered.isEmpty {
                    Text(centeredNotice)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let folder = session.revealFolder {
                    Text("In \(ExportFolder.displayPath(of: folder))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                }
                HStack {
                    if let folder = session.revealFolder {
                        Button("Show in Finder", systemImage: "folder") { ExportFolder.open(folder) }
                    }
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.large)
            }
        case .cancelled:
            notice("Export cancelled", detail: "Nothing from this export was left in the folder.", systemImage: "xmark.circle")
        case .failed(let message):
            notice("Couldn't export", detail: message, systemImage: "exclamationmark.triangle")
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 16) {
            folderLine
            LabeledContent("Format") {
                Picker("Format", selection: Binding(get: { session.format }, set: { session.chooseFormat($0) })) {
                    ForEach(FolderExportFormat.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if session.makesVertical {
                LabeledContent("Zoom") {
                    Picker("Zoom", selection: Binding(get: { session.zoom }, set: { session.chooseZoom($0) })) {
                        ForEach(FramingPreset.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if !session.endCardOptions.isEmpty {
                LabeledContent("End card") {
                    Picker("End card", selection: Binding(get: { session.endCardChoice }, set: { session.chooseEndCard($0) })) {
                        ForEach(session.endCardOptions) { Text($0.title).tag($0.choice) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
            }
            Text(details)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                session.start()
            } label: {
                Label("Export \(noun) to Folder", systemImage: "folder.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!session.canStart)
        }
    }

    @ViewBuilder
    private var folderLine: some View {
        switch session.folderStatus {
        case .ready(let url):
            HStack {
                Label(ExportFolder.displayPath(of: url), systemImage: "folder")
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Change…") { choosingFolder = true }
            }
        case .needsChoice(let problem):
            VStack(alignment: .leading, spacing: 8) {
                Text(ExportFolderCopy.prompt(for: problem))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose Export Folder…", systemImage: "folder") { choosingFolder = true }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var details: String {
        let adds = session.additions
        let with = adds.isEmpty ? "" : " with the \(ListFormatter.localizedString(byJoining: adds))"
        let made: String
        switch session.format {
        case .original:
            made = adds.isEmpty
                ? "Makes \(fileNoun): each clip copied as it is."
                : "Makes \(fileNoun): each clip made again\(with), at your Export quality."
        case .vertical:
            made = "Makes \(fileNoun), 9:16 (1080×1920)\(with). Each clip uses its aim points, or follows the play when it has none."
        case .both:
            made = "Makes \(fileNoun): an Original and a Vertical (9:16) of each clip\(with). Vertical uses each clip's aim points, or follows the play."
        }
        return "\(made) Files go in a folder named for the game, and never replace a file already there."
    }

    /// "Original" or "Vertical", for the file being made.
    private func fileKind(_ index: Int) -> String {
        let formats = session.format.formats
        return formats[index % formats.count].title
    }

    private var centeredNotice: String {
        let names = session.centered
        let list = names.count <= 3 ? ": " + ListFormatter.localizedString(byJoining: names) : ""
        return names.count == 1
            ? "Couldn't find the action in 1 clip, so its Vertical is centered\(list)."
            : "Couldn't find the action in \(names.count) clips, so their Verticals are centered\(list)."
    }

    private func notice(_ title: String, detail: String, systemImage: String) -> some View {
        VStack(spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.title3.weight(.semibold))
            Text(detail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Try Again") { session.start() }
                .buttonStyle(.borderedProminent)
                .disabled(!session.canStart)
        }
    }
}

/// What to say when the export folder has to be picked (decision 0041).
enum ExportFolderCopy {
    static func prompt(for problem: ExportFolder.Problem) -> String {
        switch problem {
        case .notChosen:
            "Choose the folder exports go in. It starts in Movies > \(AppInfo.name); you only choose once."
        case .missing, .unreadable:
            "The export folder can't be found: it may have been moved, renamed or be on a drive that isn't connected. Choose it again."
        }
    }
}

extension View {
    /// The Mac's folder picker for the export folder, starting in ~/Movies/SnagPlay (decision 0041).
    func exportFolderPicker(isPresented: Binding<Bool>, onPick: @escaping (URL) -> Void) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { onPick(url) }
        }
        .fileDialogDefaultDirectory(ExportFolder.defaultFolder)
        .onChange(of: isPresented.wrappedValue) { _, showing in
            if showing { ExportFolder.prepareDefaultFolder() }
        }
    }
}
