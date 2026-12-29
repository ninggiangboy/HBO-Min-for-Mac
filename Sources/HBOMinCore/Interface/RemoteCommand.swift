/// What the viewer asks for in TV mode, whichever device it comes from.
public enum RemoteCommand: Hashable, Sendable {
    case up, down, left, right, select, back, menu, playPause
    case rewind, forward, volumeUp, volumeDown

    /// True when holding the button down asks for it again and again.
    public var repeats: Bool {
        switch self {
        case .up, .down, .left, .right, .rewind, .forward, .volumeUp, .volumeDown: true
        case .select, .back, .menu, .playPause: false
        }
    }

    /// The command of a key on the keyboard, by its place there rather than the letter on it.
    public init?(keyCode: UInt16) {
        switch keyCode {
        case 126: self = .up
        case 125: self = .down
        case 123: self = .left
        case 124: self = .right
        case 36, 76: self = .select
        case 53: self = .back
        case 49: self = .playPause
        default: return nil
        }
    }
}
