import OSLog
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Adding or editing one organizer (decision 0037). Holds the edits until Save; a logo picked here is
/// copied into app storage at once (so the preview shows it) and removed again on Cancel, or when
/// another logo replaces it. On Save, a logo the organizer no longer uses is removed. No orphans.
@MainActor @Observable
final class OrganizerEditor: Identifiable {
    private static let log = Logger(subsystem: "Courtside", category: "Organizers")

    let id = UUID()
    /// Nil when adding.
    let organizer: Organizer?
    var name: String
    var tagline: String
    var website: String
    var accent: BrandColor
    /// The logo as it will be saved: the organizer's, a new copy, or nil.
    private(set) var logoFilename: String?
    private(set) var logoImage: UIImage?
    /// Set when a picked file couldn't be used.
    private(set) var logoError: String?

    /// Copies made while editing; any not kept on Save are removed.
    @ObservationIgnored private var copies: Set<String> = []
    @ObservationIgnored private var isFinished = false

    init(organizer: Organizer? = nil) {
        self.organizer = organizer
        name = organizer?.name ?? ""
        tagline = organizer?.tagline ?? ""
        website = organizer?.website ?? ""
        accent = organizer?.accent ?? .snagPlay
        logoFilename = organizer?.logoFilename
        loadLogoImage()
    }

    var isAdding: Bool { organizer == nil }
    var canSave: Bool { !name.trimmed.isEmpty }

    /// An image picked in Photos.
    func useLogo(data: Data) {
        replaceLogo { try StorageManager.saveOrganizerLogo(data) }
    }

    /// An image picked in Photos, as the picker hands it over.
    func useLogo(item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw OrganizerLogoError.notAnImage }
            useLogo(data: data)
        } catch {
            logoPickFailed(error)
        }
    }

    /// An image picked in Files.
    func useLogo(fileURL: URL) {
        replaceLogo { try StorageManager.saveOrganizerLogo(fromFile: fileURL) }
    }

    func logoPickFailed(_ error: Error) {
        logoError = error.localizedDescription
    }

    func removeLogo() {
        if let current = logoFilename, copies.contains(current) {
            StorageManager.removeOrganizerLogo(filename: current)
            copies.remove(current)
        }
        logoFilename = nil
        logoImage = nil
        logoError = nil
    }

    private func replaceLogo(_ copy: () throws -> String) {
        do {
            let filename = try copy()
            // A copy made earlier in this edit and now replaced is never used.
            if let current = logoFilename, copies.contains(current) {
                StorageManager.removeOrganizerLogo(filename: current)
                copies.remove(current)
            }
            copies.insert(filename)
            logoFilename = filename
            logoError = nil
            loadLogoImage()
        } catch {
            Self.log.error("Logo import failed: \(error.localizedDescription, privacy: .public)")
            logoError = error.localizedDescription
        }
    }

    private func loadLogoImage() {
        logoImage = logoFilename.flatMap { UIImage(contentsOfFile: StorageManager.organizerLogoURL(filename: $0).path) }
    }

    /// Saves the organizer (adding it if new). Returns false when the name is empty.
    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard canSave else { return false }
        let target = organizer ?? Organizer(name: name.trimmed)
        if organizer == nil { context.insert(target) }
        let previous = target.logoFilename
        target.name = name.trimmed
        target.tagline = tagline.trimmed.nonEmpty
        target.website = website.trimmed.nonEmpty
        target.accent = accent
        target.logoFilename = logoFilename
        try? context.save()
        if let previous, previous != logoFilename { StorageManager.removeOrganizerLogo(filename: previous) }
        for copy in copies where copy != logoFilename { StorageManager.removeOrganizerLogo(filename: copy) }
        copies = []
        isFinished = true
        return true
    }

    /// Leaves without saving: logos picked during this edit are removed; the organizer's own stays.
    func cancel() {
        guard !isFinished else { return }
        for copy in copies { StorageManager.removeOrganizerLogo(filename: copy) }
        copies = []
        isFinished = true
    }
}
