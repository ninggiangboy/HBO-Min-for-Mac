import HBOMinCore
import SwiftUI

/// The sidebar and the pages it leads to.
struct LibraryView: View {
    @Bindable var model: AppModel

    @AppStorage(Preference.showsGenres) private var showsGenres = true
    @State private var profileName: String?
    /// Where the pages begin, beside the sidebar.
    @State private var pagesStart = 0.0

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { model.section }, set: { model.select($0 ?? .home) })) {
                entry(.search)
                entry(.home)
                entry(.movies)
                entry(.series)
                entry(.hbo)
                entry(.categories)
                Section("Library") { entry(.saved) }
                Section("Genres", isExpanded: $showsGenres) {
                    ForEach(LibrarySection.genres, id: \.self, content: entry)
                }
            }
            // Read again after the site has been open, where the profile can be changed.
            .task(id: model.libraryVersion) {
                if let profile = await model.catalog.profile() {
                    profileName = profile.name
                    model.playback.use(profile: profile)
                }
            }
            .safeAreaBar(edge: .bottom) {
                Menu {
                    Button("Switch Profile", systemImage: "person.2") { model.openSite("/profile-picker") }
                    Button("Open Website", systemImage: "safari") { model.openSite() }
                } label: {
                    Label {
                        Text(profileName ?? String(localized: "Profile")).font(.body.weight(.medium)).lineLimit(1)
                    } icon: {
                        Image(systemName: "person.crop.circle.fill").font(.title).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 225, max: 300)
        } detail: {
            NavigationStack(path: $model.path) {
                Group {
                    if let route = model.section.route {
                        PageView(path: CatalogPath.route(route), heading: model.section.title,
                                 grid: model.section == .categories, isFront: model.path.isEmpty)
                            // Each entry starts as a new page rather than showing the last one while loading.
                            .id(model.section)
                    } else {
                        SearchView(isFront: model.path.isEmpty)
                    }
                }
                .navigationTitle(model.section.title)
                .toolbar(removing: .title)
                .modifier(MiniPlayerRoom(playback: model.playback, start: $pagesStart))
                .navigationDestination(for: String.self) { route in
                    PageView(path: CatalogPath.route(route), route: route,
                             heading: LibrarySection.leading(to: route)?.title,
                             grid: route == LibrarySection.categories.route, isFront: model.path.last == route, back: { _ = model.path.popLast() })
                        .toolbar(removing: .title)
                        .modifier(MiniPlayerRoom(playback: model.playback, start: $pagesStart))
                }
            }
        }
        // Over the pages rather than among them: opening one takes the last one out of the window.
        .overlay(alignment: .bottom) {
            if model.playback.isMinimized, let video = model.playback.native.player {
                MiniPlayer(playback: model.playback, video: video,
                           expand: model.expandPlayer, close: model.closePlayer)
                    .padding(.leading, pagesStart)
                    .transition(.opacity)
            }
        }
        .tint(Theme.accent)
    }

    private func entry(_ entry: LibrarySection) -> some View {
        Label(entry.title, systemImage: entry.icon).tag(entry).listItemTint(Theme.accent)
    }
}

/// Leaves room under a page for its last row to scroll clear of the small player, and tells where
/// the page begins so the player can be centred under it.
private struct MiniPlayerRoom: ViewModifier {
    let playback: PlaybackController
    @Binding var start: Double

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).minX } action: { start = $0 }
            .safeAreaPadding(.bottom, playback.isMinimized ? MiniPlayer.height : 0)
    }
}
