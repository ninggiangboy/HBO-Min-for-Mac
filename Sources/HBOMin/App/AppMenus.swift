import HBOMinCore
import SwiftUI

/// The "Playback" menu.
struct PlaybackMenu: View {
    let model: AppModel

    @AppStorage(Preference.floatOnTop) private var floatOnTop = false
    @AppStorage(Preference.syncProgress) private var syncProgress = false

    var body: some View {
        @Bindable var native = model.playback.native
        Button("Play / Pause") { model.togglePlay() }
            .keyboardShortcut(.return, modifiers: .command)
        Button("Back 10 Seconds") { model.seek(by: -10) }
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
        Button("Forward 10 Seconds") { model.seek(by: 10) }
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        Button("Picture in Picture") { model.togglePictureInPicture() }
            .keyboardShortcut("p", modifiers: [.command, .option])
        Button(model.playback.isMinimized ? "Open Player" : "Shrink Player") {
            if model.playback.isMinimized { model.expandPlayer() } else { model.minimizePlayer() }
        }
        .keyboardShortcut("m", modifiers: [.command, .shift])
        .disabled(!model.playback.isActive)
        Button("Stop") { model.closePlayer() }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!model.playback.isActive)
        Picker("Subtitle Size", selection: $native.subtitleSize) {
            Text("Small").tag(80)
            Text("Medium").tag(100)
            Text("Large").tag(130)
            Text("Extra Large").tag(170)
        }
        Toggle("Save Watch Progress to Account", isOn: $syncProgress)
        Divider()
        Toggle("Keep on Top", isOn: $floatOnTop)
            .keyboardShortcut("t", modifiers: [.command, .option])
    }
}

/// The "Go" menu.
struct NavigationMenu: View {
    let model: AppModel

    var body: some View {
        Button("Home") { model.go(to: .home) }
            .keyboardShortcut("h", modifiers: [.command, .shift])
        Button("Search") { model.go(to: .search) }
            .keyboardShortcut("f", modifiers: .command)
        Button("My List") { model.go(to: .saved) }
            .keyboardShortcut("l", modifiers: [.command, .shift])
        Button("Back") { model.goBack() }
            .keyboardShortcut("[", modifiers: .command)
        Button("Reload") { model.reload() }
            .keyboardShortcut("r", modifiers: .command)
        Divider()
        Toggle("Record API Structure (Reloads Page)",
               isOn: Binding(get: { model.site.recorder.isRecording }, set: { model.site.setRecording($0) }))
        Button("Open Log Folder") { NSWorkspace.shared.open(AppFiles.folder) }
    }
}

/// The choice of interface language, in the app's own menu.
struct LanguageMenu: View {
    @State private var chosen = AppLanguage.chosen

    var body: some View {
        Picker("Language", selection: $chosen) {
            ForEach(AppLanguage.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        .onChange(of: chosen) {
            AppLanguage.chosen = chosen
            let alert = NSAlert()
            alert.messageText = String(localized: "The language changes the next time you open HBO Min.")
            alert.runModal()
        }
    }
}
