import AppKit
import HBOMinCore
import SwiftUI

/// Everything TV mode remembers while it is on, and where each command from the viewer goes.
@MainActor @Observable
final class TVModel {
    enum MenuEntry: Hashable {
        case section(LibrarySection), settings, exit

        static let all: [Self] = [.search, .home, .movies, .series, .hbo, .categories, .saved].map(section)
            + [.settings, .exit]
    }

    let input = TVInput()
    let settings: TVSettings
    let player: TVPlayer
    /// The entry chosen in the menu down the side, or nil while it is closed.
    private(set) var menu: MenuEntry?
    private(set) var isShowingSettings = false
    /// A short message that goes away by itself, since a dialog would need a pointer.
    private(set) var notice: LocalizedStringKey?

    @ObservationIgnored private unowned let app: AppModel
    /// The pages between the start of the section and the one on show, by the way there.
    @ObservationIgnored private var pages: [[String]: TVPage] = [:]
    @ObservationIgnored private var noticeEnd: Task<Void, Never>?

    init(app: AppModel) {
        self.app = app
        settings = TVSettings(native: app.playback.native)
        player = TVPlayer(playback: app.playback) { [unowned app] in app.closePlayer() }
        input.onCommand = { [weak self] in self?.handle($0) ?? false }
        input.onText = { [weak self] in self?.type($0) ?? false }
    }

    /// The page on show. It keeps its place while others are opened over it.
    var page: TVPage {
        let way = ["\(app.section)"] + app.path
        // Pages that were left are not needed again.
        pages = pages.filter { way.starts(with: $0.key) }
        if let page = pages[way] { return page }
        let page = TVPage(app: app, section: app.section, route: app.path.last) { [weak self] in self?.show(notice: $0) }
        pages[way] = page
        return page
    }

    /// Puts away what is over the pages, when the menu bar leads somewhere else.
    func closeOverlays() { (menu, isShowingSettings) = (nil, false) }

    func show(notice: LocalizedStringKey) {
        self.notice = notice
        noticeEnd?.cancel()
        noticeEnd = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self.notice = nil }
        }
    }

    // MARK: Commands

    private func handle(_ command: RemoteCommand) -> Bool {
        if app.site.isShowing { return handleOverSite(command) }
        NSCursor.setHiddenUntilMouseMoves(true)
        if app.playback.isActive {
            player.handle(command)
        } else if menu != nil {
            handleInMenu(command)
        } else if command == .menu {
            openMenu()
        } else if isShowingSettings {
            if command == .back { isShowingSettings = false } else { settings.handle(command) }
        } else if command == .back {
            goBack()
        } else if !page.handle(command), command == .left {
            openMenu()
        }
        return true
    }

    /// The site has controls of its own, so it keeps every key but the one that leads out of it.
    private func handleOverSite(_ command: RemoteCommand) -> Bool {
        if command == .back {
            app.returnToLibrary()
            return true
        }
        guard input.pad != nil else { return false }
        switch command {
        case .select, .playPause: app.togglePlay()
        case .left, .rewind: app.seek(by: -SkipStep.seconds)
        case .right, .forward: app.seek(by: SkipStep.seconds)
        default: break
        }
        return true
    }

    private func type(_ text: String?) -> Bool {
        guard !app.isLibraryCovered, menu == nil, !isShowingSettings, page.isSearch else { return false }
        page.type(text)
        return true
    }

    /// Back to the page before, then to the start, and from there to the menu.
    private func goBack() {
        if !app.path.isEmpty {
            app.goBack()
        } else if app.section != .home {
            app.select(.home)
        } else {
            openMenu()
        }
    }

    // MARK: Menu

    private func openMenu() {
        let section = MenuEntry.section(app.section)
        menu = isShowingSettings ? .settings : MenuEntry.all.contains(section) ? section : .section(.categories)
    }

    private func handleInMenu(_ command: RemoteCommand) {
        guard let menu, let index = MenuEntry.all.firstIndex(of: menu) else { return }
        switch command {
        case .up: self.menu = MenuEntry.all[max(index - 1, 0)]
        case .down: self.menu = MenuEntry.all[min(index + 1, MenuEntry.all.count - 1)]
        case .right, .back, .menu: self.menu = nil
        case .select: choose(menu)
        default: break
        }
    }

    func choose(_ entry: MenuEntry) {
        closeOverlays()
        switch entry {
        case .section(let section): app.select(section)
        case .settings: isShowingSettings = true
        case .exit: app.setTVMode(false)
        }
    }
}
