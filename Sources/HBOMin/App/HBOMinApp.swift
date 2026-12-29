import SwiftUI

@main
struct HBOMinApp: App {
    @State private var model: AppModel
    @AppStorage(Preference.floatOnTop) private var floatOnTop = false
    @NSApplicationDelegateAdaptor private var quitting: QuitDelegate

    init() {
        Preference.registerDefaults()
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
        let model = AppModel()
        _model = State(initialValue: model)
        QuitDelegate.beforeQuit = { [weak model] in model?.playback.endProgress() }
    }

    var body: some Scene {
        Window("HBO Min", id: "main") {
            RootView(model: model, floatOnTop: floatOnTop)
                .environment(model)
                .frame(minWidth: 800, minHeight: 500)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(after: .appSettings) { LanguageMenu() }
            CommandMenu("Playback") { PlaybackMenu(model: model) }
            CommandMenu("Go") { NavigationMenu(model: model) }
        }
    }
}
