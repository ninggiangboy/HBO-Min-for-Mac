import SwiftUI

/// The window: the site, the library over it, and the film over both.
struct RootView: View {
    let model: AppModel

    @AppStorage(Preference.floatOnTop) private var floatOnTop = false
    @AppStorage(Preference.appearance) private var appearance = Appearance.system
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // The web view stays in the window: it serves the catalog while the library covers it.
            SiteView(site: model.site, close: model.returnToLibrary)
                .opacity(model.site.isShowing ? 1 : 0)
                .allowsHitTesting(model.site.isShowing)

            // Kept alive while hidden, so scroll position and search text survive playback.
            Group {
                if let tv = model.tv {
                    TVRootView(app: model, tv: tv)
                } else {
                    LibraryView(model: model).background(.background)
                }
            }
            .opacity(model.isLibraryCovered ? 0 : 1)
            .disabled(model.isLibraryCovered)
            .allowsHitTesting(!model.isLibraryCovered)

            if let video = model.playback.native.player, !model.playback.isMinimized {
                if let tv = model.tv {
                    TVPlayerView(playback: model.playback, video: video, player: tv.player, input: tv.input,
                                 percent: tv.settings.scale)
                } else {
                    PlayerScreen(playback: model.playback, video: video, close: model.minimizePlayer,
                                 showDetails: model.showDetails)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                }
            }
        }
        .background(WindowLevel(floats: floatOnTop))
        .background(TVWindow(input: model.tv?.input))
        .onChange(of: appearance, initial: true) { appearance.apply() }
    }
}
