import AppKit
import GameController
import HBOMinCore

/// Listens to the keyboard and to every game controller, and passes on what they ask for.
@MainActor @Observable
final class TVInput {
    /// The controller used last, or nil once the keyboard has been used since.
    private(set) var pad: GCExtendedGamepad?

    /// Returns false to leave a key to whatever else would take it.
    @ObservationIgnored var onCommand: (RemoteCommand) -> Bool = { _ in false }
    /// Text typed on the keyboard, or nil for the delete key. Returns false when nothing takes text.
    @ObservationIgnored var onText: (String?) -> Bool = { _ in false }
    @ObservationIgnored weak var window: NSWindow?

    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var connections: [any NSObjectProtocol] = []
    @ObservationIgnored private var readers: [ObjectIdentifier: PadReader] = [:]
    @ObservationIgnored private var holding: Task<Void, Never>?

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.take(event) else { return event }
            return nil
        }
        connections = [
            NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.listen() }
            },
            NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.forgetLostPads() }
            },
        ]
        listen()
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        connections.forEach(NotificationCenter.default.removeObserver)
        connections = []
        holding?.cancel()
        for controller in GCController.controllers() { controller.extendedGamepad?.valueChangedHandler = nil }
        readers = [:]
        pad = nil
    }

    // MARK: Keyboard

    private func take(_ event: NSEvent) -> Bool {
        // Other windows, dialogs and menu shortcuts keep their keys.
        guard let window, event.window === window, window.attachedSheet == nil,
              event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
        if pad != nil { pad = nil }
        return takeText(event) || takeCommand(event)
    }

    private func takeText(_ event: NSEvent) -> Bool {
        if event.keyCode == 51 { return onText(nil) }
        guard let text = event.characters, !text.isEmpty,
              text.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) || $0 == " " }) else { return false }
        return onText(text)
    }

    private func takeCommand(_ event: NSEvent) -> Bool {
        guard let command = RemoteCommand(keyCode: event.keyCode) else { return false }
        // Holding a key down must not keep choosing or going back.
        if event.isARepeat, !command.repeats { return true }
        return onCommand(command)
    }

    // MARK: Controllers

    private func listen() {
        for controller in GCController.controllers() {
            controller.extendedGamepad?.valueChangedHandler = { [weak self] pad, _ in
                // Called on the main queue, which is where controllers report unless told otherwise.
                MainActor.assumeIsolated { self?.read(pad) }
            }
        }
    }

    private func forgetLostPads() {
        let known = GCController.controllers().compactMap(\.extendedGamepad)
        readers = readers.filter { reader in known.contains { ObjectIdentifier($0) == reader.key } }
        if let pad, !known.contains(where: { $0 === pad }) { self.pad = nil }
    }

    private func read(_ pad: GCExtendedGamepad) {
        guard window?.isKeyWindow == true, window?.attachedSheet == nil else { return }
        var reader = readers[ObjectIdentifier(pad)] ?? PadReader()
        let commands = reader.commands(for: PadState(pad), at: ProcessInfo.processInfo.systemUptime)
        readers[ObjectIdentifier(pad)] = reader
        if !commands.isEmpty, self.pad !== pad { self.pad = pad }
        for command in commands { _ = onCommand(command) }
        // A controller only reports changes, so what is held has to be looked at again.
        holding?.cancel()
        guard reader.isHolding else { return }
        holding = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(30))
            if !Task.isCancelled { self?.read(pad) }
        }
    }
}
