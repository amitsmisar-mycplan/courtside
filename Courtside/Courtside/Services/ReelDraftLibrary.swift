import Foundation

@MainActor @Observable
final class ReelDraftLibrary {
    private(set) var drafts: [ReelDraft] = []
    var error: String?
    func reload() {
        do {
            drafts = try StorageManager.loadReelDrafts()
            error = nil
        } catch { self.error = error.localizedDescription }
    }
    func delete(_ draft: ReelDraft) {
        do {
            try StorageManager.deleteReelDraft(draft)
            reload()
        } catch { self.error = error.localizedDescription }
    }
}
