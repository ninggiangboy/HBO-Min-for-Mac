import AppKit

/// Holds the app open for a moment so the last position reaches the service.
final class QuitDelegate: NSObject, NSApplicationDelegate {
    /// Returns the last progress report still being sent, or nil when there is nothing to wait for.
    @MainActor static var beforeQuit: (@MainActor () -> Task<Void, Never>?)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let pending = Self.beforeQuit?() else { return .terminateNow }
        var replied = false
        func reply() {
            if !replied { sender.reply(toApplicationShouldTerminate: true) }
            replied = true
        }
        Task { await pending.value; reply() }
        // A dead connection must not keep the app from closing.
        Task { try? await Task.sleep(for: .seconds(3)); reply() }
        return .terminateLater
    }
}
