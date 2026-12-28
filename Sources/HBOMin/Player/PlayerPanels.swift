import AVFoundation
import SwiftUI

/// The list opened over the film. Controls stay on screen while one is open.
enum PlayerPanel {
    case tracks, speed, episodes
}

struct TrackPanel: View {
    let playback: PlaybackController
    let importSubtitles: () -> Void

    private var native: NativePlayer { playback.native }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            if native.isSettled {
                if let audio = native.trackMenus.first(where: { $0.id == "audio" }) {
                    column(audio.title) { options(of: audio) }
                }
                // Always there, so a title without subtitles can be given some.
                VStack(alignment: .leading, spacing: 8) {
                    column(String(localized: "Subtitles")) { subtitles }
                    importControls
                }
            } else {
                Text("Loading…").foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxHeight: 340)
    }

    private func column(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 2, content: rows)
            }
        }
        .frame(width: 200)
    }

    private func options(of menu: TrackMenu, isReplaced: Bool = false,
                         choosing: @escaping () -> Void = {}) -> some View {
        ForEach(menu.options, id: \.self) { option in
            PanelRow(name: option.displayName(with: AppLanguage.locale),
                     isChosen: !isReplaced && menu.selected == option) {
                choosing()
                native.select(option, in: menu)
            }
        }
    }

    @ViewBuilder private var subtitles: some View {
        let menu = native.trackMenus.first { $0.id == "subtitles" }
        let showsImported = playback.imported?.isShown == true
        if menu?.allowsNone != false {
            PanelRow(name: String(localized: "Off"), isChosen: !showsImported && menu?.selected == nil) {
                playback.showImportedSubtitles(false)
                if let menu { native.select(nil, in: menu) }
            }
        }
        if let imported = playback.imported {
            PanelRow(name: imported.name, isChosen: showsImported) { playback.showImportedSubtitles(true) }
        }
        if let menu {
            options(of: menu, isReplaced: showsImported) { playback.showImportedSubtitles(false) }
        }
    }

    private var importControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            if let imported = playback.imported, imported.isShown {
                Stepper(value: Binding(get: { imported.delay }, set: playback.setSubtitleDelay),
                        step: 0.25) {
                    Text("Delay: \(imported.delay.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))) s")
                        .monospacedDigit()
                }
                .help("Raise it when subtitles appear too early, lower it when they appear too late")
            }
            Button("Import Subtitles…", systemImage: "plus", action: importSubtitles)
        }
        .frame(width: 200, alignment: .leading)
    }
}

struct SpeedPanel: View {
    let native: NativePlayer

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach([0.5, 0.75, 1, 1.25, 1.5], id: \.self) { speed in
                PanelRow(name: speed == 1 ? String(localized: "Normal") : "\(speed.formatted())×",
                         isChosen: native.speed == speed) { native.speed = speed }
            }
        }
        .padding(12)
        .frame(width: 150)
    }
}

private struct PanelRow: View {
    let name: String
    let isChosen: Bool
    let choose: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").opacity(isChosen ? 1 : 0)
                Text(name).fontWeight(isChosen ? .semibold : .regular)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.primary.opacity(hovered ? 0.1 : 0), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
