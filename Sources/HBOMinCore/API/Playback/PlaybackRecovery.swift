/// Decides whether a stream that broke off is asked for again, and after how long.
public struct PlaybackRecovery: Equatable, Sendable {
    private static let delays: [Duration] = [.seconds(1), .seconds(4), .seconds(10)]
    /// Seconds of further playback after which an earlier break no longer counts.
    private static let forgiveness = 60.0

    private var tries = 0
    private var lastBreak = 0.0

    public init() {}

    /// Nil when the native player should give up. A stream that never played is not tried again,
    /// because the same request would be refused again. `time` is on the stream's clock.
    public mutating func delay(afterBreakAt time: Double, hadPlayed: Bool) -> Duration? {
        if hadPlayed, time - lastBreak > Self.forgiveness { tries = 0 }
        guard hadPlayed || tries > 0, tries < Self.delays.count else { return nil }
        lastBreak = time
        defer { tries += 1 }
        return Self.delays[tries]
    }
}
