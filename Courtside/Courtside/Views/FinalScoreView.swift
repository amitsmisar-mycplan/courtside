import SwiftData
import SwiftUI

struct FinalScoreView: View {
    let game: Game
    let modelContext: ModelContext
    let finish: () -> Void
    @State private var draft: GameScoreDraft
    @State private var saveError: String?

    init(game: Game, modelContext: ModelContext, finish: @escaping () -> Void) {
        self.game = game
        self.modelContext = modelContext
        self.finish = finish
        _draft = State(initialValue: GameScoreDraft(game: game))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Us", text: $draft.ours)
                        .accessibilityLabel("Our final score")
                    TextField("Them", text: $draft.theirs)
                        .accessibilityLabel("Opponent final score")
                } header: {
                    Text(game.displayTitle)
                } footer: {
                    Text("Enter both final scores (0–999), or skip if the game isn't over. You can edit the score later in Game Details.")
                }
                .keyboardType(.numberPad)
                if let saveError {
                    Text(saveError).foregroundStyle(.red)
                }
            }
            .navigationTitle("Final Score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip", action: finish)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            try draft.save(to: game, in: modelContext)
                            finish()
                        } catch {
                            saveError = "Couldn't save the score. Try again or skip."
                        }
                    }
                    .disabled(!draft.isValid)
                }
            }
        }
        .interactiveDismissDisabled()
    }
}
