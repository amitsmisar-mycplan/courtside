import PhotosUI
import SwiftData
import SwiftUI

/// Settings → Organizers (decision 0037): the branding profiles an end card can credit. Add, edit,
/// delete. Only a name, a line, a website, a color and a logo: no teams, rosters or accounts.
struct OrganizersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Organizer.name) private var organizers: [Organizer]
    @State private var editor: OrganizerEditor?
    @State private var deleting: Organizer?

    var body: some View {
        List {
            Section {
                ForEach(organizers) { organizer in
                    Button {
                        editor = OrganizerEditor(organizer: organizer)
                    } label: {
                        OrganizerRow(organizer: organizer)
                    }
                    .foregroundStyle(.primary)
                    .swipeActions {
                        Button("Delete", role: .destructive) { deleting = organizer }
                    }
                }
                Button("Add Organizer", systemImage: "plus") { editor = OrganizerEditor() }
            } footer: {
                Text("Pick an organizer as the end card when saving a clip: their logo, name, line and website on their color, with \"\(BrandingCopy.madeWith)\" underneath.")
            }
        }
        .navigationTitle("Organizers")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editor) { editor in
            OrganizerEditorView(editor: editor)
        }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "organizer")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible,
            presenting: deleting
        ) { organizer in
            Button("Delete Organizer", role: .destructive) {
                StorageManager.deleteOrganizer(organizer, in: modelContext)
            }
        } message: { _ in
            Text(OrganizerEditorView.deleteMessage)
        }
    }
}

private struct OrganizerRow: View {
    let organizer: Organizer

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(uiColor: organizer.accent.uiColor))
                .frame(width: 28, height: 28)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.15)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(organizer.name)
                if let tagline = organizer.tagline {
                    Text(tagline).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if organizer.logoFilename != nil {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Has a logo")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit")
    }
}

/// Add or edit one organizer. Nothing is saved until Save; Cancel drops a logo picked here.
struct OrganizerEditorView: View {
    let editor: OrganizerEditor

    static let deleteMessage = "Its logo is removed from the app. Clips and videos you've already saved keep their end card."

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var confirmDelete = false

    var body: some View {
        @Bindable var editor = editor
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $editor.name)
                        .textInputAutocapitalization(.words)
                    TextField("Tagline (optional)", text: $editor.tagline)
                    TextField("Website (optional)", text: $editor.website)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } footer: {
                    Text("Shown on the end card: the name, one line under it, and the website as text.")
                }
                Section {
                    ColorPicker("Card color", selection: Binding(
                        get: { Color(uiColor: editor.accent.uiColor) },
                        set: { editor.accent = BrandColor(UIColor($0)) }
                    ), supportsOpacity: false)
                }
                logoSection
                if !editor.isAdding {
                    Section {
                        Button("Delete Organizer", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(editor.isAdding ? "New Organizer" : "Edit Organizer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        editor.cancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if editor.save(in: modelContext) { dismiss() }
                    }
                    .disabled(!editor.canSave)
                }
            }
        }
        .interactiveDismissDisabled()
        .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task { await editor.useLogo(item: item) }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url): editor.useLogo(fileURL: url)
            case .failure(let error): editor.logoPickFailed(error)
            }
        }
        .confirmationDialog("Delete \(editor.organizer?.name ?? "organizer")?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Organizer", role: .destructive) {
                editor.cancel()
                if let organizer = editor.organizer { StorageManager.deleteOrganizer(organizer, in: modelContext) }
                dismiss()
            }
        } message: {
            Text(Self.deleteMessage)
        }
    }

    private var logoSection: some View {
        Section {
            if let image = editor.logoImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 120)
                    .padding(8)
                    .background(Color(uiColor: editor.accent.uiColor), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityLabel("Logo on the card color")
            }
            Button("Choose from Photos", systemImage: "photo.on.rectangle") { showPhotos = true }
            Button("Choose from Files", systemImage: "folder") { showFiles = true }
            if editor.logoFilename != nil {
                Button("Remove Logo", systemImage: "trash", role: .destructive) { editor.removeLogo() }
            }
            if let error = editor.logoError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Logo (optional)")
        } footer: {
            Text("\(AppInfo.name) keeps its own copy. A logo with a transparent background looks best on the card color.")
        }
    }
}
