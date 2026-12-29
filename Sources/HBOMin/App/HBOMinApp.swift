import SwiftUI

@main
struct HBOMinApp: App {
    @State private var model: AppModel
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
            RootView(model: model)
                .environment(model)
                .frame(minWidth: 800, minHeight: 500)
        }
        .defaultSize(width: 1280, height: 800)
        .commands { AppCommands(model: model) }

        Settings { SettingsView(model: model) }
    }
}
