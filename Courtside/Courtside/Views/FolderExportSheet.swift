import SwiftUI

/// Mac: exporting clips into the export folder (decision 0041). Where they'll go and what they'll carry,
/// then progress with Cancel, then a confirmation with Show in Finder.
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

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .ready:
            ready
        case .exporting:
            VStack(spacing: 12) {
                Text(count == 1 ? "Making the clip…" : "Making clip \(session.current + 1) of \(count)…")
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
                Label(count == 1 ? "Exported 1 clip" : "Exported \(count) clips", systemImage: "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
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
        let made = adds.isEmpty
            ? "Each clip is copied as it is."
            : "Each clip is made again with the \(ListFormatter.localizedString(byJoining: adds)), at your Export quality."
        return "\(made) Files go in a folder named for the game, and never replace a file already there."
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
