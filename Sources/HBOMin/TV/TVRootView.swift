import HBOMinCore
import SwiftUI

/// The interface of TV mode: a page of the catalog or the settings, with the menu over it.
struct TVRootView: View {
    let app: AppModel
    let tv: TVModel

    var body: some View {
        GeometryReader { proxy in
            let page = tv.page
            let unit = TVSize.unit(for: proxy.size, percent: tv.settings.scale)
            ZStack(alignment: .leading) {
                if tv.isShowingSettings {
                    TVSettingsView(settings: tv.settings, isFront: tv.menu == nil)
                } else {
                    TVPageView(page: page, isFront: tv.menu == nil,
                               columns: TVSize.columns(width: proxy.size.width, unit: unit))
                        .id(ObjectIdentifier(page))
                        .transition(.opacity)
                }
                TVMenu(tv: tv)
            }
            .overlay(alignment: .bottomTrailing) {
                TVHints(input: tv.input, select: tv.isShowingSettings && tv.menu == nil ? "Change" : "Select", back: "Back")
            }
            .overlay(alignment: .top) { notice }
            .animation(.easeOut(duration: 0.2), value: ObjectIdentifier(page))
            .environment(\.tvUnit, unit)
        }
        .background(.black)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .task(id: app.libraryVersion) { await app.readProfile() }
    }

    @ViewBuilder private var notice: some View {
        if let notice = tv.notice {
            Text(notice)
                .tvFont(28, .medium)
                .padding(24)
                .background(.black.opacity(0.8), in: .capsule)
                .padding(.top, 40)
                .transition(.opacity)
        }
    }
}

/// The menu down the side. Closed, only a mark at the edge shows that it is there.
private struct TVMenu: View {
    let tv: TVModel

    @Environment(\.tvUnit) private var unit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            if tv.menu == nil {
                Capsule().fill(.white.opacity(0.4)).frame(width: 6 * unit, height: 130 * unit).padding(.leading, 30 * unit)
                    .accessibilityHidden(true)
            } else {
                LinearGradient(stops: [.init(color: .black.opacity(0.96), location: 0.6), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 760 * unit)
                VStack(alignment: .leading, spacing: 6 * unit) {
                    ForEach(TVModel.MenuEntry.all, id: \.self) { entry in
                        if entry == .settings {
                            Rectangle().fill(.white.opacity(0.2)).frame(width: 400 * unit, height: 1).padding(.vertical, 14 * unit)
                        }
                        row(entry)
                    }
                }
                .padding(.leading, 60 * unit)
                .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
            }
        }
        .frame(maxHeight: .infinity)
        .animation(.easeOut(duration: 0.2), value: tv.menu == nil)
    }

    private func row(_ entry: TVModel.MenuEntry) -> some View {
        let isChosen = tv.menu == entry
        return Button { tv.choose(entry) } label: {
            HStack(spacing: 22 * unit) {
                Image(systemName: icon(entry)).frame(width: 44 * unit)
                Text(title(entry))
                Spacer(minLength: 0)
            }
            .tvFont(32, isChosen ? .semibold : .regular)
            .foregroundStyle(isChosen ? .black : .white.opacity(0.8))
            .padding(.horizontal, 26 * unit)
            .frame(width: 440 * unit, height: 72 * unit)
            .background(isChosen ? .white : .clear, in: .rect(cornerRadius: 16 * unit))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func title(_ entry: TVModel.MenuEntry) -> String {
        switch entry {
        case .section(let section): section.title
        case .settings: String(localized: "Settings")
        case .exit: String(localized: "Leave TV Mode")
        }
    }

    private func icon(_ entry: TVModel.MenuEntry) -> String {
        switch entry {
        case .section(let section): section.icon
        case .settings: "gearshape"
        case .exit: "rectangle.portrait.and.arrow.right"
        }
    }
}

private struct TVSettingsView: View {
    let settings: TVSettings
    let isFront: Bool

    @Environment(\.tvUnit) private var unit

    var body: some View {
        VStack(alignment: .leading, spacing: 14 * unit) {
            Text("Settings").tvFont(60, .bold).padding(.bottom, 26 * unit)
            ForEach(Array(settings.lines.enumerated()), id: \.offset) { index, line in
                let isChosen = isFront && settings.chosen == index
                Button { settings.choose(index) } label: {
                    HStack(spacing: 20 * unit) {
                        Text(line.title)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.left").opacity(isChosen ? 0.6 : 0)
                        Text(line.value)
                        Image(systemName: "chevron.right").opacity(isChosen ? 0.6 : 0)
                    }
                    .tvFont(32, isChosen ? .semibold : .regular)
                    .foregroundStyle(isChosen ? .black : .white)
                    .padding(.horizontal, 34 * unit)
                    .frame(width: 1200 * unit, height: 84 * unit)
                    .background(isChosen ? .white : .white.opacity(0.1), in: .rect(cornerRadius: 18 * unit))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Text("The language changes the next time you open HBO Min.")
                .tvFont(24)
                .opacity(settings.waitsForLanguage ? 0.7 : 0)
        }
        .padding(.leading, TVSize.margin * unit)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
