import SwiftData
import SwiftUI

struct PlayerHighlightSheet: View {
    let clip: Clip
    let source: URL
    let modelContext: ModelContext
    @Environment(\.dismiss) private var dismiss
    @State private var session: PlayerHighlightSession?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let session {
                    VStack(spacing: 16) {
                        if session.isPreviewing {
                            PlayerSurface(player: session.player).frame(height: 260)
                        } else {
                            framePicker(session)
                            Text("Scrub to a frame, then tap or drag the ring onto your player.")
                                .font(.subheadline)
                            Slider(value: Binding(get: { session.selectedTime }, set: { session.selectFrame($0) }),
                                   in: 0...max(0.001, session.timeLimit))
                                .accessibilityLabel("Highlight frame")
                            Text(String(format: "Frame at %.2f seconds", session.selectedTime)).font(.caption)
                            HStack {
                                Text("Ring size")
                                Slider(value: Binding(get: { session.radius }, set: { session.radius = $0 }), in: 0.04...0.4)
                                    .accessibilityLabel("Ring size")
                            }
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 20) { previewActions(session) }
                            VStack(spacing: 12) { previewActions(session) }
                        }
                        if session.isBuilding || session.isLoading { ProgressView() }
                        Text("Adds a one-second freeze on export. Clip audio pauses, then resumes with the action. Reel music continues.")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Changing the frame clears the ring so you can identify the player again. For Vertical exports, check that your crop includes the player.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.padding()
                    .alert("Couldn't highlight player", isPresented: Binding(get: { session.error != nil }, set: { if !$0 { session.error = nil } })) {
                        Button("OK", role: .cancel) { session.error = nil }
                    } message: { Text(session.error ?? "") }
                } else { ProgressView() }
            }
            .navigationTitle("Highlight Player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if session?.save(in: modelContext) == true { dismiss() } }
                        .disabled(session?.canSave != true)
                }
            }
        }
        .interactiveDismissDisabled()
        .task {
            if session == nil { session = PlayerHighlightSession(clip: clip, source: source); await session?.load() }
        }
        .onDisappear { session?.close() }
    }

    @ViewBuilder private func previewActions(_ session: PlayerHighlightSession) -> some View {
        if session.isPreviewing {
            Button("Edit Frame") { session.editFrame() }
        } else {
            Button("Preview", systemImage: "play.circle") { session.preview() }
                .accessibilityLabel("Preview Highlight")
                .disabled(!session.canSave)
        }
        if session.canRemove {
            Button("Remove Highlight", role: .destructive) {
                if session.save(in: modelContext, removing: true) { dismiss() }
            }
        }
    }

    private func framePicker(_ session: PlayerHighlightSession) -> some View {
        GeometryReader { geometry in
            let size = session.previewSize(in: geometry.size)
            ZStack {
                if let image = session.image {
                    Image(uiImage: image).resizable().frame(width: size.width, height: size.height)
                } else { Color.black }
                if let center = session.center {
                    Circle().stroke(.black.opacity(0.85), lineWidth: 5)
                        .overlay { Circle().stroke(Color(red: 0.25, green: 1, blue: 0.4), lineWidth: 3) }
                        .frame(width: size.height * session.radius * 2, height: size.height * session.radius * 2)
                        .position(x: center.x * size.width, y: center.y * size.height)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { session.place(at: $0.location, size: size) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Choose player position")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { session.place(at: CGPoint(x: size.width / 2, y: size.height / 2), size: size) }
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }.frame(height: 260)
    }
}
