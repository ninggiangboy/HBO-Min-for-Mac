import SwiftUI

/// The light or dark look of the interface. The film itself is always on black.
enum Appearance: String, CaseIterable {
    case system, light, dark

    var name: LocalizedStringKey {
        switch self {
        case .system: "Same as System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// Applies to every window.
    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Keeps the window it is in above those of other apps. Every window of the app needs it, or one
/// that does not float would open behind one that does.
struct WindowLevel: NSViewRepresentable {
    let floats: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        // The window is attached after the first update.
        Task { @MainActor in view.window?.level = floats ? .floating : .normal }
    }
}
