import AVFoundation
import SwiftUI

/// The list opened above the control bar. Controls stay on screen while one is open.
enum PlayerPanel {
    case tracks, speed
}

struct TrackPanel: View {
    let native: NativePlayer

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(native.trackMenus) { menu in
                VStack(alignment: .leading, spacing: 8) {
                    Text(menu.title).font(.headline)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            if menu.allowsNone {
                                PanelRow(name: String(localized: "Off"), isChosen: menu.selected == nil) { native.select(nil, in: menu) }
                            }
                            ForEach(menu.options, id: \.self) { option in
                                PanelRow(name: option.displayName(with: AppLanguage.locale),
                                         isChosen: menu.selected == option) { native.select(option, in: menu) }
                            }
                        }
                    }
                }
                .frame(width: 200)
            }
            if native.trackMenus.isEmpty { Text("Loading…").foregroundStyle(.secondary) }
        }
        .padding(16)
        .frame(maxHeight: 300)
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
