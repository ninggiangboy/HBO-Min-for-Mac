import SwiftUI

enum SettingsTab: String {
    case general, playback, subtitles, shortcuts
}

/// The Settings window.
struct SettingsView: View {
    let model: AppModel

    @AppStorage(Preference.settingsTab) private var tab = SettingsTab.general
    @AppStorage(Preference.floatOnTop) private var floatOnTop = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gearshape", value: .general) { GeneralSettings() }
            Tab("Playback", systemImage: "play.rectangle", value: .playback) {
                PlaybackSettings(native: model.playback.native)
            }
            Tab("Subtitles", systemImage: "captions.bubble", value: .subtitles) {
                SubtitleSettings(playback: model.playback)
            }
            Tab("Shortcuts", systemImage: "keyboard", value: .shortcuts) { ShortcutList() }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .tint(Theme.accent)
        .background(WindowLevel(floats: floatOnTop))
    }
}

private struct GeneralSettings: View {
    @AppStorage(Preference.appearance) private var appearance = Appearance.system
    @AppStorage(Preference.floatOnTop) private var floatOnTop = false
    @State private var language = AppLanguage.chosen
    /// What the app was using when this opened, to tell whether there is a change to wait for.
    @State private var current = AppLanguage.chosen

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $language) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .onChange(of: language) { AppLanguage.chosen = language }
            } footer: {
                if language != current { note("The language changes the next time you open HBO Min.") }
            }
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Keep on Top", isOn: $floatOnTop)
            }
        }
    }
}

private struct PlaybackSettings: View {
    let native: NativePlayer

    @AppStorage(Preference.autoplayNext) private var autoplayNext = true
    @AppStorage(Preference.autoSkip) private var autoSkip = false
    @AppStorage(Preference.skipSeconds) private var skipSeconds = 10
    @AppStorage(Preference.defaultSpeed) private var defaultSpeed = 1.0
    @AppStorage(Preference.syncProgress) private var syncProgress = true

    var body: some View {
        Form {
            Section {
                Toggle("Play Next Episode Automatically", isOn: $autoplayNext)
                Toggle("Skip Intros and Recaps Automatically", isOn: $autoSkip)
            } footer: {
                note("Go back to an intro or recap to watch it.")
            }
            Section {
                Picker("Back and Forward By", selection: $skipSeconds) {
                    ForEach(SkipStep.choices, id: \.self) { Text("\($0) seconds").tag($0) }
                }
                Picker("Default Speed", selection: $defaultSpeed) {
                    ForEach(NativePlayer.speeds, id: \.self) { Text(NativePlayer.name(ofSpeed: $0)).tag($0) }
                }
                .onChange(of: defaultSpeed) { native.speed = defaultSpeed }
            }
            Section {
                Toggle("Save Watch Progress to Account", isOn: $syncProgress)
            } footer: {
                note("When this is off, where you stopped is remembered on this Mac only.")
            }
        }
    }
}

private struct SubtitleSettings: View {
    @Bindable var playback: PlaybackController

    var body: some View {
        @Bindable var native = playback.native
        Form {
            Section {
                Picker("Subtitle Size", selection: $native.subtitleSize) {
                    Text("Small").tag(80)
                    Text("Medium").tag(100)
                    Text("Large").tag(130)
                    Text("Extra Large").tag(170)
                }
            }
            Section {
                Toggle("Show Imported Subtitles with Title's Own", isOn: $playback.showsBothSubtitles)
            } footer: {
                note("Shows the file's subtitles above the title's own")
            }
        }
    }
}

/// The keys that work while a film is open. Those that work anywhere are in the menus.
private struct ShortcutList: View {
    @AppStorage(Preference.skipSeconds) private var skipSeconds = 10

    var body: some View {
        Form {
            Section {
                row(String(localized: "Space"), "Play / Pause")
                row("← →", "Back or Forward \(SkipStep.valid(skipSeconds)) Seconds")
                row("↑ ↓", "Volume")
                row("M", "Mute")
                row("C", "Subtitles On or Off")
                row("N", "Next Episode")
                row("E", "Episodes")
                row("↩", "Skip Intro or Play Next Episode")
                row("I", "Details")
                row("F", "Full Screen")
                row("esc", "Close or Shrink Player")
            } header: {
                Text("While a Film Is Open")
            } footer: {
                note("The menus show the shortcuts that work anywhere.")
            }
        }
    }

    private func row(_ key: String, _ action: LocalizedStringKey) -> some View {
        LabeledContent(action) { Text(key).font(.body.monospaced()).foregroundStyle(.primary) }
    }
}

@MainActor private func note(_ text: LocalizedStringKey) -> some View {
    Text(text).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
}
