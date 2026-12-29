/// What the player offers to do at a moment of the stream.
public enum PlayerPrompt: Equatable, Sendable {
    case enterProgramme(to: Double)
    case skip(PlaybackMarker.Kind, to: Double)
    case upNext
}

extension PlaybackOffer {
    public func prompt(at time: Double) -> PlayerPrompt? {
        // A jump of under a second is not worth a button.
        if time < programmeStart - 1 { return .enterProgramme(to: programmeStart) }
        if let marker = markers.first(where: { $0.kind != .credits && time >= $0.start && time < $0.end - 1 }) {
            return .skip(marker.kind, to: marker.end)
        }
        let credits = markers.first { $0.kind == .credits }?.start
            ?? programmeDuration.map { programmeStart + $0 }
        return credits.map { time >= $0 } == true ? .upNext : nil
    }
}

/// Skips intros and recaps without being asked, each once, so going back to one shows it.
public struct AutoSkip: Equatable, Sendable {
    private var skipped: Set<Double> = []

    public init() {}

    /// Where to jump to now, or nil to carry on.
    public mutating func target(for prompt: PlayerPrompt?) -> Double? {
        guard case .skip(_, let end) = prompt, skipped.insert(end).inserted else { return nil }
        return end
    }
}
