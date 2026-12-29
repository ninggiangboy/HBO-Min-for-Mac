import HBOMinCore
import SwiftUI

/// One page of the catalog in TV mode: what it holds, what is chosen on it, and what choosing does.
@MainActor @Observable
final class TVPage {
    struct Line: Equatable {
        enum Kind: Equatable { case keys(Int), failure, buttons, tabs, seasons, order, cards }

        var focus: FocusLine
        var kind: Kind
        var railID: String?
        /// Index in the row of the line's first card.
        var offset = 0
    }

    enum Key: Hashable { case character(String), space, delete }

    static let keyboard: [[Key]] = [
        "abcdefghijklm".map { .character(String($0)) }, "nopqrstuvwxyz".map { .character(String($0)) },
        "0123456789".map { .character(String($0)) } + [.space, .delete],
    ]

    let isSearch: Bool
    /// The name of the page, for one that is not about a single title.
    let heading: String
    private let route: String?
    /// True for a page opened from another, which may be about a single title.
    private let isPushed: Bool
    private let isGridPage: Bool

    private(set) var catalogPage: CatalogPage?
    private(set) var failure: String?
    private(set) var attempt = 0
    private(set) var place = FocusPlace()
    /// What the viewer has typed, and what of it has been looked up.
    private(set) var text = ""
    private(set) var submitted = ""
    /// How many cards fit beside each other in a grid.
    var columns = 4

    private var tab: String?
    private var seasons: [String: String] = [:]
    private var orders: [String: ShelfOrder] = [:]
    /// The cards of each row, as the rows report them. A row still loading has no entry.
    private var shelves: [String: [CatalogItem]] = [:]
    @ObservationIgnored private var feeds: [String: RailFeed] = [:]
    @ObservationIgnored private unowned let app: AppModel
    @ObservationIgnored private let notify: (LocalizedStringKey) -> Void

    init(app: AppModel, section: LibrarySection, route: String?, notify: @escaping (LocalizedStringKey) -> Void) {
        (self.app, self.notify) = (app, notify)
        let listed = route.flatMap(LibrarySection.leading)
        self.route = route ?? section.route
        isSearch = route == nil && section == .search
        isPushed = route != nil && listed == nil
        isGridPage = isSearch || self.route == LibrarySection.categories.route
        heading = (route == nil ? section : listed)?.title ?? ""
    }

    // MARK: What is on the page

    /// The catalog address, or nil while there is nothing to look up.
    var path: String? {
        if isSearch { return submitted.isEmpty ? nil : CatalogPath.search(submitted) }
        return route.map(CatalogPath.route)
    }
    private var isTitlePage: Bool { isPushed && catalogPage?.hero != nil }
    private var content: PageContent {
        PageContent(page: catalogPage, isTitlePage: isTitlePage, grid: isGridPage, tab: tab)
    }
    /// The film or series the page is about, if it is about one.
    var subject: CatalogItem? { isTitlePage ? catalogPage?.hero : nil }
    /// True for a page that lists many titles, which has no room for the details of one.
    var isList: Bool { isGridPage || !content.tabs.isEmpty }
    var tabs: [CatalogPage.Tab] { content.tabs }
    var chosenTab: String? { content.tab }
    var isEmpty: Bool { catalogPage != nil && rails.isEmpty && subject == nil }

    /// The rows of cards. What a Mac page shows large is a row like the others here, since the card
    /// chosen fills the screen anyway.
    var rails: [Rail] {
        isGridPage ? content.rails : content.rows(featured: String(localized: "Featured"))
    }

    /// The name over a row. A list of everything has the ways to sort it there instead.
    func heading(of rail: Rail) -> String? {
        rail.isAlphabetical ? nil : feed(of: rail).title(of: rail).flatMap { $0.isEmpty ? nil : $0 }
    }

    func isGrid(_ rail: Rail) -> Bool { isGridPage || rail.isAlphabetical }
    func season(of rail: Rail) -> String { seasons[rail.id] ?? rail.seasons?.selected ?? "" }
    func order(of rail: Rail) -> ShelfOrder { orders[rail.id] ?? .title }
    func offersSeasons(_ rail: Rail) -> Bool { (rail.seasons?.options.count ?? 0) > 1 }
    func cards(of rail: Rail) -> [CatalogItem] { shelves[rail.id] ?? [] }

    func feed(of rail: Rail) -> RailFeed {
        // Rows of different searches can share an ID.
        let key = "\(rail.id) \(rail.search)"
        if let feed = feeds[key] { return feed }
        let feed = RailFeed()
        feeds[key] = feed
        return feed
    }

    /// The things to choose from, from top to bottom.
    var lines: [Line] {
        var lines: [Line] = []
        func add(_ kind: Line.Kind, _ id: String, _ count: Int?, rail: String? = nil) {
            lines.append(Line(focus: FocusLine(id: id, count: count), kind: kind, railID: rail))
        }
        if isSearch {
            for (index, row) in Self.keyboard.enumerated() { add(.keys(index), "keys \(index)", row.count) }
        }
        guard failure == nil else {
            add(.failure, "failure", 2)
            return lines
        }
        if let subject { add(.buttons, "buttons", app.isSaved(subject) == nil ? 1 : 2) }
        if !tabs.isEmpty { add(.tabs, "tabs", tabs.count) }
        for rail in rails {
            if offersSeasons(rail) { add(.seasons, "seasons \(rail.id)", rail.seasons?.options.count, rail: rail.id) }
            let count = shelves[rail.id]?.count
            if rail.isAlphabetical, count != 0 { add(.order, "order \(rail.id)", ShelfOrder.allCases.count, rail: rail.id) }
            guard isGrid(rail), let count, count > 0 else {
                add(.cards, "cards \(rail.id)", count, rail: rail.id)
                continue
            }
            for start in stride(from: 0, to: count, by: columns) {
                let line = FocusLine(id: "cards \(rail.id) \(start)", count: min(columns, count - start), grid: rail.id)
                lines.append(Line(focus: line, kind: .cards, railID: rail.id, offset: start))
            }
        }
        return lines
    }

    /// The line chosen and what is chosen on it.
    var chosen: (line: Line, column: Int)? {
        let lines = lines
        return place.row(in: lines.map(\.focus)).map { (lines[$0], place.column(in: lines[$0].focus)) }
    }

    /// The card chosen, if it is a card.
    var chosenCard: CatalogItem? {
        guard let chosen, chosen.line.kind == .cards, let railID = chosen.line.railID,
              let items = shelves[railID], items.indices.contains(chosen.line.offset + chosen.column) else { return nil }
        return app.playback.history.applied(to: items[chosen.line.offset + chosen.column])
    }

    // MARK: Reading it

    func load() async {
        guard let path else {
            (catalogPage, failure) = (nil, nil)
            return
        }
        failure = nil
        do {
            catalogPage = try await app.catalog.page(path)
        } catch is CancellationError {
        } catch {
            failure = error.localizedDescription
        }
    }

    /// Looks up what was typed, once the viewer has stopped typing.
    func submit() async {
        try? await Task.sleep(for: .milliseconds(400))
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !Task.isCancelled, query != submitted else { return }
        (submitted, catalogPage, shelves, feeds) = (query, nil, [:], [:])
    }

    func report(_ items: [CatalogItem]?, of rail: Rail) { shelves[rail.id] = items }

    func sortingFailed(in rail: Rail) {
        orders[rail.id] = .title
        notify("The list could not be sorted. Try again.")
    }

    // MARK: Commands

    /// False when there is nothing further that way.
    func handle(_ command: RemoteCommand) -> Bool {
        let lines = lines.map(\.focus)
        switch command {
        case .up: return place.move(.up, in: lines)
        case .down: return place.move(.down, in: lines)
        case .left: return place.move(.left, in: lines)
        case .right: return place.move(.right, in: lines)
        case .select:
            if let chosen { choose(chosen.line, chosen.column) }
            return true
        case .playPause:
            // Plays what is chosen without opening its page first.
            if let item = chosenCard, item.editID != nil { app.playback.play(item) }
            return true
        default: return true
        }
    }

    /// Chooses something on the page, as a click on it also does.
    func choose(_ line: Line, _ column: Int) {
        place.choose(line.focus, column: column, in: lines.map(\.focus))
        let rail = line.railID.flatMap { id in rails.first { $0.id == id } }
        switch line.kind {
        case .keys(let row):
            switch Self.keyboard[row][column] {
            case .character(let character): type(character)
            case .space: type(" ")
            case .delete: type(nil)
            }
        case .failure: if column == 0 { app.openSite() } else { attempt += 1 }
        case .buttons: if column == 0 { play() } else { toggleSaved() }
        case .tabs: tab = tabs[column].id
        case .seasons:
            guard let rail, let picker = rail.seasons, picker.options[column].id != season(of: rail) else { return }
            seasons[rail.id] = picker.options[column].id
            place.forget("cards \(rail.id)")
        case .order:
            guard let rail else { return }
            orders[rail.id] = ShelfOrder.allCases[column]
            place.forget(rail.id)
        case .cards:
            let index = line.offset + column
            if let items = line.railID.flatMap({ shelves[$0] }), items.indices.contains(index) { app.open(items[index]) }
        }
    }

    /// Adds to what is being searched for, or takes the last character away.
    func type(_ text: String?) {
        if let text { self.text += text } else { _ = self.text.popLast() }
    }

    private func play() {
        if let subject { app.playback.play(subject, route: route) }
    }

    private func toggleSaved() {
        guard let subject else { return }
        Task { if await !app.toggleSaved(subject) { notify("My List could not be changed. Try again.") } }
    }
}
