import AVFoundation
import HBOMinCore
import SwiftUI

/// The menu bar, apart from what macOS puts there by itself.
struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        SidebarCommands()
        CommandGroup(after: .sidebar) { ViewMenu(model: model) }
        CommandMenu("Playback") { PlaybackMenu(model: model) }
        CommandMenu("Go") { NavigationMenu(model: model) }
        CommandGroup(replacing: .help) { HelpMenu() }
    }
}

/// What the app adds to the "View" menu.
private struct ViewMenu: View {
    let model: AppModel

    @AppStorage(Preference.floatOnTop) private var floatOnTop = false

    var body: some View {
        Button("Reload") { model.reload() }
            .keyboardShortcut("r", modifiers: .command)
        Toggle("Keep on Top", isOn: $floatOnTop)
            .keyboardShortcut("t", modifiers: [.command, .option])
        Toggle("TV Mode", isOn: Binding(get: { model.tv != nil }, set: model.setTVMode))
            .keyboardShortcut("t", modifiers: [.command, .shift])
        Divider()
    }
}

/// The "Playback" menu. Reads nothing that changes with every moment of the film, or it would be
/// rebuilt while open.
private struct PlaybackMenu: View {
    let model: AppModel

    @AppStorage(Preference.skipSeconds) private var skipSeconds = 10

    private var playback: PlaybackController { model.playback }
    private var native: NativePlayer { playback.native }
    /// True while either player has something to control.
    private var canControl: Bool { playback.isActive || model.site.isShowing }

    var body: some View {
        let step = SkipStep.valid(skipSeconds)
        Group {
            Button(playTitle) { model.togglePlay() }
                .keyboardShortcut(.return, modifiers: .command)
            Button("Back \(step) Seconds") { model.seek(by: -step) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Button("Forward \(step) Seconds") { model.seek(by: step) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        }
        .disabled(!canControl)
        Button("Next Episode") { playback.playNext() }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(playback.upNext == nil)
        Button("Stop") { model.closePlayer() }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!playback.isActive)
        Divider()
        Group {
            Menu("Audio") { AudioMenu(playback: playback) }
            Menu("Subtitles") { SubtitleMenu(playback: playback, isTV: model.tv != nil) }
            Menu("Playback Speed") {
                ForEach(NativePlayer.speeds, id: \.self) { speed in
                    Toggle(NativePlayer.name(ofSpeed: speed),
                           isOn: Binding(get: { native.speed == speed }, set: { _ in native.speed = speed }))
                }
            }
        }
        .disabled(!playback.isActive)
        Divider()
        Button("Picture in Picture") { model.togglePictureInPicture() }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(!canControl)
        Button(playback.isMinimized ? "Open Player" : "Shrink Player") {
            if playback.isMinimized { model.expandPlayer() } else { model.minimizePlayer() }
        }
        .keyboardShortcut("m", modifiers: [.command, .shift])
        .disabled(!playback.isActive || model.tv != nil)
    }

    /// The site's player does not tell whether it is playing.
    private var playTitle: LocalizedStringKey {
        guard playback.isActive else { return "Play / Pause" }
        return native.isPaused ? "Play" : "Pause"
    }
}

private struct AudioMenu: View {
    let playback: PlaybackController

    private var native: NativePlayer { playback.native }

    var body: some View {
        if let menu = native.trackMenus.first(where: { $0.id == "audio" }) {
            ForEach(menu.options, id: \.self) { option in
                Toggle(option.displayName(with: AppLanguage.locale),
                       isOn: Binding(get: { menu.selected == option }, set: { _ in native.select(option, in: menu) }))
            }
            Divider()
        }
        Button("Volume Up") { native.changeVolume(by: 0.05) }
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])
        Button("Volume Down") { native.changeVolume(by: -0.05) }
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
        Button(native.isMuted ? "Unmute" : "Mute") { native.isMuted.toggle() }
    }
}

/// The same choices as the list in the player.
private struct SubtitleMenu: View {
    let playback: PlaybackController
    let isTV: Bool

    var body: some View {
        if playback.canTurnOffSubtitles {
            Toggle("Off", isOn: Binding(get: { !playback.isShowingSubtitles }, set: { _ in playback.turnOffSubtitles() }))
        }
        if let imported = playback.imported {
            Toggle(imported.name, isOn: Binding(get: { imported.isShown }, set: { _ in playback.chooseImportedSubtitles() }))
        }
        ForEach(playback.native.subtitleMenu?.options ?? [], id: \.self) { option in
            Toggle(option.displayName(with: AppLanguage.locale),
                   isOn: Binding(get: { playback.isShowing(subtitle: option) }, set: { _ in playback.choose(subtitle: option) }))
        }
        Divider()
        // The dialog belongs to the open player.
        Button("Import Subtitles…") { playback.isImportingSubtitles = true }
            .disabled(playback.isMinimized || isTV)
    }
}

/// The "Go" menu.
private struct NavigationMenu: View {
    let model: AppModel

    var body: some View {
        Button("Back") { model.goBack() }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!model.canGoBack)
        Divider()
        Button("Search") { model.go(to: .search) }
            .keyboardShortcut("f", modifiers: .command)
        Button("Home") { model.go(to: .home) }
            .keyboardShortcut("h", modifiers: [.command, .shift])
        section(.movies)
        section(.series)
        section(.hbo)
        section(.categories)
        Button("My List") { model.go(to: .saved) }
            .keyboardShortcut("l", modifiers: [.command, .shift])
        Menu("Genres") {
            ForEach(LibrarySection.genres, id: \.self, content: section)
        }
        Divider()
        Button("Switch Profile") { model.openSite("/profile-picker") }
        Button("Open Website") { model.openSite() }
    }

    private func section(_ target: LibrarySection) -> some View {
        Button(target.title) { model.go(to: target) }
    }
}

/// There is no help book, so the menu leads to what is worth looking up.
private struct HelpMenu: View {
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Preference.settingsTab) private var tab = SettingsTab.general

    var body: some View {
        Button("Keyboard Shortcuts") {
            tab = .shortcuts
            openSettings()
        }
    }
}
