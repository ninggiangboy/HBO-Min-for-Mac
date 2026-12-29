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
                    column(audio.title) {
                        ForEach(audio.options, id: \.self) { option in
                            PanelRow(name: option.displayName(with: AppLanguage.locale), isChosen: audio.selected == option) {
                                native.select(option, in: audio)
                            }
                        }
                    }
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


    @ViewBuilder private var subtitles: some View {
        if playback.canTurnOffSubtitles {
            PanelRow(name: String(localized: "Off"), isChosen: !playback.isShowingSubtitles,
                     choose: playback.turnOffSubtitles)
        }
        if let imported = playback.imported {
            PanelRow(name: imported.name, isChosen: imported.isShown, choose: playback.chooseImportedSubtitles)
        }
        ForEach(native.subtitleMenu?.options ?? [], id: \.self) { option in
            PanelRow(name: option.displayName(with: AppLanguage.locale), isChosen: playback.isShowing(subtitle: option)) {
                playback.choose(subtitle: option)
            }
        }
    }

    private var importControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            if let imported = playback.imported, imported.isShown {
                if native.subtitleMenu?.options.isEmpty == false {
                    Toggle("Show with Title's Subtitles",
                           isOn: Binding(get: { playback.showsBothSubtitles }, set: { playback.showsBothSubtitles = $0 }))
                        .help("Shows the file's subtitles above the title's own")
                }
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
