import SwiftUI

/// The window: the site, the library over it, and the film over both.
struct RootView: View {
    let model: AppModel
    let floatOnTop: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // The web view stays in the window: it serves the catalog while the library covers it.
            SiteView(site: model.site, floatOnTop: floatOnTop, close: model.returnToLibrary)
                .opacity(model.site.isShowing ? 1 : 0)
                .allowsHitTesting(model.site.isShowing)

            // Kept alive while hidden, so scroll position and search text survive playback.
            LibraryView(model: model)
                .background(.background)
                .opacity(model.isLibraryCovered ? 0 : 1)
                .disabled(model.isLibraryCovered)
                .allowsHitTesting(!model.isLibraryCovered)

            if let video = model.playback.native.player, !model.playback.isMinimized {
                PlayerScreen(playback: model.playback, video: video, close: model.minimizePlayer,
                             showDetails: model.showDetails)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
            }
        }
    }
}
