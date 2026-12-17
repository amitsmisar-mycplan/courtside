import SwiftData

enum GameResult: String {
    case win = "W", loss = "L", tie = "T"

    var title: String {
        switch self {
        case .win: "Win"
        case .loss: "Loss"
        case .tie: "Tie"
        }
    }
}

/// Draft values stay separate from the game until Save succeeds. Skip never writes anything.
struct GameScoreDraft {
    var ours: String
    var theirs: String

    init(game: Game) {
        ours = game.ourScore.map(String.init) ?? ""
        theirs = game.theirScore.map(String.init) ?? ""
    }

    static func score(_ text: String) -> Int? {
        guard !text.isEmpty, text.count <= 3,
              text.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return nil }
        return Int(text)
    }

    var isValid: Bool { Self.score(ours) != nil && Self.score(theirs) != nil }

    @MainActor func save(to game: Game, in context: ModelContext) throws {
        guard let ours = Self.score(ours), let theirs = Self.score(theirs) else { return }
        let previous = (game.ourScore, game.theirScore)
        game.ourScore = ours
        game.theirScore = theirs
        do {
            try context.save()
        } catch {
            game.ourScore = previous.0
            game.theirScore = previous.1
            throw error
        }
    }
}
