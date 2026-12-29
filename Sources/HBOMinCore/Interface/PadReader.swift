import GameController

/// What is held down on a game controller at one moment.
public struct PadState: Equatable, Sendable {
    /// Where the direction pad or the left stick points, from -1 to 1. Up and right are positive.
    public var x, y: Double
    public var buttons: Set<RemoteCommand>

    public init(x: Double = 0, y: Double = 0, buttons: Set<RemoteCommand> = []) {
        (self.x, self.y, self.buttons) = (x, y, buttons)
    }

    public init(_ pad: GCExtendedGamepad) {
        let usesPad = pad.dpad.xAxis.value != 0 || pad.dpad.yAxis.value != 0
        let stick = usesPad ? pad.dpad : pad.leftThumbstick
        let all: [(GCControllerButtonInput, RemoteCommand)] = [
            (pad.buttonA, .select), (pad.buttonB, .back), (pad.buttonX, .playPause), (pad.buttonMenu, .menu),
            (pad.leftShoulder, .rewind), (pad.rightShoulder, .forward),
            (pad.leftTrigger, .volumeDown), (pad.rightTrigger, .volumeUp),
        ]
        self.init(x: Double(stick.xAxis.value), y: Double(stick.yAxis.value),
                  buttons: Set(all.filter(\.0.isPressed).map(\.1)))
    }
}

/// Turns what is held down on a controller into commands, repeating those that repeat.
public struct PadReader: Sendable {
    private static let firstRepeat = 0.4, nextRepeats = 0.12
    /// A stick has to go this far to count, and come back this far before it stops counting, so one
    /// resting near the edge does not flicker.
    private static let engages = 0.55, releases = 0.35

    /// What is held, and when each is due again.
    private var held: [RemoteCommand: Double] = [:]

    public init() {}

    /// True while there is something to repeat.
    public var isHolding: Bool { held.keys.contains(where: \.repeats) }

    /// The commands since the last call. Call when something changes, and now and then while holding.
    public mutating func commands(for state: PadState, at time: Double) -> [RemoteCommand] {
        var now = state.buttons
        if let direction = direction(of: state) { now.insert(direction) }
        held = held.filter { now.contains($0.key) }
        var commands: [RemoteCommand] = []
        for command in now {
            if let due = held[command] {
                guard command.repeats, time >= due else { continue }
                held[command] = time + Self.nextRepeats
            } else {
                held[command] = time + Self.firstRepeat
            }
            commands.append(command)
        }
        return commands
    }

    private func direction(of state: PadState) -> RemoteCommand? {
        let isSideways = abs(state.x) > abs(state.y)
        let direction: RemoteCommand = isSideways ? (state.x > 0 ? .right : .left) : (state.y > 0 ? .up : .down)
        let reach = max(abs(state.x), abs(state.y))
        return reach >= (held[direction] == nil ? Self.engages : Self.releases) ? direction : nil
    }
}
