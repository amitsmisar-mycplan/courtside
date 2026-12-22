import SwiftUI

struct SavedReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var library = ReelDraftLibrary()
    @State private var selected: ReelDraft?
    @State private var deleting: ReelDraft?

    var body: some View {
        NavigationStack {
            List {
                if let error = library.error {
                    Section {
                        Text(error).foregroundStyle(.secondary)
                        Button("Try Again") { library.reload() }
                    }
                }
                if library.drafts.isEmpty && library.error == nil {
                    ContentUnavailableView("No saved reels", systemImage: "film.stack",
                                           description: Text("Choose Save Draft while making a reel or recap to finish it later."))
                }
                ForEach(library.drafts) { draft in
                    Button { selected = draft } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(draft.displayTitle).foregroundStyle(.primary)
                            Text("\(draft.state.isRecap ? "Recap" : "Reel") · \(draft.state.entries.count) \(draft.state.entries.count == 1 ? "clip" : "clips")")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(draft.updatedAt, style: .date).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions { Button("Delete", role: .destructive) { deleting = draft } }
                    .contextMenu { Button("Delete Draft", role: .destructive) { deleting = draft } }
                }
            }
            .navigationTitle("Saved Reels")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .task { library.reload() }
        .fullScreenCover(item: $selected, onDismiss: { library.reload() }) { draft in
            ReelFlowView(kind: draft.state.isRecap ? .recap : .game, draft: draft)
        }
        .confirmationDialog("Delete this draft?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting
        ) { draft in
            Button("Delete Draft", role: .destructive) { library.delete(draft) }
        } message: { _ in
            Text("Only the saved arrangement and its music copy will be removed. Your clips and game videos stay in the library.")
        }
    }
}
