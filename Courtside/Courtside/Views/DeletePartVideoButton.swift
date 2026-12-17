import SwiftData
import SwiftUI

/// Shared explicit confirmation on iPhone and Mac. The part record is never removed.
struct DeletePartVideoButton: View {
    let part: GamePart
    var delete: (() throws -> Void)? = nil
    @Environment(\.modelContext) private var modelContext
    @State private var confirming = false
    @State private var errorMessage: String?

    var body: some View {
        Button("Delete Video…", systemImage: "trash") { confirming = true }
            .buttonStyle(.borderless)
            .foregroundStyle(.red)
            .disabled(!part.isVideoAvailable)
            .accessibilityLabel("Delete \(part.title) video")
            .confirmationDialog("Delete \(part.title)'s video?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Delete Video (\(Format.bytes(part.videoFileSize)))", role: .destructive) {
                    do {
                        if let delete { try delete() }
                        else { try StorageManager.deletePartVideo(part, in: modelContext) }
                    } catch {
                        errorMessage = "Couldn't finish deleting the video. \(error.localizedDescription)"
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Only this part's source video is deleted. Its marks and existing clips are kept. You can't make missing clips, add marks, find moments, or trim from this source afterward. Other parts and Keep settings are unchanged. This cannot be undone.")
            }
            .alert("Couldn't delete video", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
    }
}
