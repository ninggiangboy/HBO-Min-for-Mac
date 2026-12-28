import SwiftUI

enum Theme {
    /// Pine green, lighter on dark backgrounds so icons and marks stay readable.
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.36, green: 0.78, blue: 0.63, alpha: 1)
            : NSColor(srgbRed: 0.11, green: 0.42, blue: 0.33, alpha: 1)
    })
}
