import Foundation

/// One manually chosen frame. Stored time is in the part's video; export plans use file seconds.
struct PlayerHighlight: Codable, Hashable, Sendable {
    var time: Double
    var x: Double
    var y: Double
    /// Ring radius as a fraction of upright video height.
    var radius: Double = 0.12
    static let holdDuration = 1.0

    var isValid: Bool {
        time.isFinite && time >= 0 && x.isFinite && y.isFinite && radius.isFinite
            && (0...1).contains(x) && (0...1).contains(y) && (0.04...0.4).contains(radius)
    }
    func onFile(window: ClipWindow, timeline: AimTimeline) -> PlayerHighlight? {
        guard isValid, time >= window.start, time < window.end else { return nil }
        var result = self
        result.time = timeline.fileTime(time)
        return result
    }
}

extension Clip {
    var playerHighlight: PlayerHighlight? {
        get {
            guard let data = playerHighlightData,
                  let value = try? JSONDecoder().decode(PlayerHighlight.self, from: data), value.isValid else { return nil }
            return value
        }
        set { playerHighlightData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }
    func exportHighlight(slowMo: Bool) -> PlayerHighlight? {
        playerHighlight?.onFile(window: window, timeline: AimTimeline(clipStart: startSeconds, slowMo: slowMo ? self.slowMo : nil))
    }
}
