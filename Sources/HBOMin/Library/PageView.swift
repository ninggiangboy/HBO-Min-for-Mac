import HBOMinCore
import SwiftUI

/// One catalog page: a featured title, then rows of items, all reachable with the keyboard.
struct PageView: View {
    let path: String
    var route: String?
    /// A large title above the rows, for a page without a featured picture.
    var heading: String?
    var grid = false
    /// True while this page is the one the keyboard should drive.
    var isFront = true
    var back: (() -> Void)?

    @Environment(AppModel.self) private var model
    @State private var page: CatalogPage?
    @State private var failure: String?
    @State private var attempt = 0
    @State private var cursor = ShelfCursor()
    /// The cards of each row, as the rows report them. A row still loading has no entry.
    @State private var shelves: [String: [CatalogItem]] = [:]
    /// The season chosen in each row that offers several, where it is not the first one shown.
    @State private var seasons: [String: String] = [:]
    /// The tab chosen, where it is not the first one.
    @State private var tab: String?
    /// How each list of everything is sorted, where it is not by title.
    @State private var orders: [String: ShelfOrder] = [:]
    @State private var listFailed = false
    @State private var size = CGSize.zero
    /// The chosen card is only marked once the keyboard has been used.
    @State private var usingKeys = false
    @FocusState private var hasFocus: Bool
    @State private var slide = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// True when the featured title is what the page is about, not one a menu page picked out.
    private var isTitlePage: Bool { page?.hero != nil && route != nil }
    private var content: PageContent { PageContent(page: page, isTitlePage: isTitlePage, grid: grid, tab: tab) }
    private var takesKeys: Bool { isFront && !model.isLibraryCovered && page != nil }

    private func isGrid(_ rail: Rail) -> Bool { grid || rail.isAlphabetical }

    /// How many cards fit beside each other in a grid of cards like these.
    private func columns(for items: [CatalogItem]) -> Int {
        let width = items.first.map(Card.width) ?? Card.posterWidth
        return max(1, Int((size.width - 2 * Shelf.margin + Shelf.spacing) / (width + Shelf.spacing)))
    }

    private func map(of content: PageContent) -> ShelfMap {
        let grids = Set(content.rails.filter(isGrid).map(\.id))
        return ShelfMap(hasFeatured: content.featured(slide: slide) != nil, hasTabs: !content.tabs.isEmpty,
                        railIDs: content.rails.map(\.id),
                        withSeasons: Set(content.rails.filter { $0.seasons != nil }.map(\.id)),
                        withOrder: Set(content.rails.filter(\.isAlphabetical).map(\.id)),
                        cardCounts: shelves.mapValues(\.count),
                        columns: shelves.filter { grids.contains($0.key) }.mapValues(columns))
    }

    /// What to scroll to for a line. A grid is taller than the window, so its parts have names of their own.
    private func anchor(of line: ShelfMap.Line) -> String {
        guard let railID = line.railID else { return line.control == .tabs ? "tabs" : "hero" }
        if line.control == .order { return RailView.headerID(railID) }
        guard let cards = shelves[railID], cards.indices.contains(line.offset), line.control == nil,
              page?.rails.first(where: { $0.id == railID }).map(isGrid) == true else { return railID }
        return RailView.cardID(cards[line.offset], in: railID)
    }

    private func selection(in rail: Rail) -> Int? {
        guard usingKeys, case .card(rail.id, let index) = map(of: content).target(at: cursor) else { return nil }
        return index
    }

    private func season(of rail: Rail) -> String { seasons[rail.id] ?? rail.seasons?.selected ?? "" }

    private func choosesSeason(of rail: Rail) -> Bool {
        usingKeys && map(of: content).target(at: cursor) == .seasons(railID: rail.id)
    }

    private func order(of rail: Rail) -> ShelfOrder { orders[rail.id] ?? .title }

    private func choosesOrder(of rail: Rail) -> Bool {
        usingKeys && map(of: content).target(at: cursor) == .order(railID: rail.id)
    }

    var body: some View {
        let content = content
        let featured = content.featured(slide: slide)
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if let featured {
                        hero(featured, in: content)
                            .id("hero")
                    }
                    if let heading, page != nil, featured == nil {
                        Text(heading).font(.largeTitle.bold()).padding(.horizontal, Shelf.margin)
                    }
                    if !content.tabs.isEmpty { tabPicker(content).id("tabs") }
                    ForEach(content.rails) { rail in
                        RailView(rail: rail, grid: isGrid(rail), selected: selection(in: rail),
                                 season: season(of: rail), choosesSeason: choosesSeason(of: rail),
                                 chooseSeason: { seasons[rail.id] = $0 },
                                 order: order(of: rail), choosesOrder: choosesOrder(of: rail),
                                 chooseOrder: { orders[rail.id] = $0 },
                                 report: { shelves[rail.id] = $0 })
                            // Starts over for another search, whose row can have the same ID.
                            .id(rail.search)
                            .id(rail.id)
                    }
                }
                .padding(.bottom, 32)
                .padding(.top, featured == nil ? 16 : 0)
            }
            // The featured picture reaches the top of the window, behind the toolbar.
            .ignoresSafeArea(edges: featured == nil ? [] : .top)
            .toolbarBackgroundVisibility(featured == nil ? .automatic : .hidden, for: .windowToolbar)
            .focusable()
            .focusEffectDisabled()
            .focused($hasFocus)
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return, .escape]) { press in
                handle(press.key, scroll: scroll)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onChange(of: takesKeys, initial: true) { if takesKeys { hasFocus = true } }
        .overlay {
            if let failure {
                ContentUnavailableView {
                    Label(failure, systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Sign In") { model.openSite() }.buttonStyle(.glassProminent)
                    Button("Try Again") { attempt += 1 }.buttonStyle(.glass)
                }
            } else if page == nil {
                ProgressView()
            } else if page?.rails.isEmpty == true && page?.hero == nil {
                ContentUnavailableView("Nothing Here", systemImage: "film")
            }
        }
        .task(id: "\(path) \(attempt) \(model.libraryVersion)") {
            failure = nil
            do {
                page = try await model.catalog.page(path)
            } catch is CancellationError {
            } catch {
                failure = error.localizedDescription
            }
        }
        .onChange(of: path) {
            (cursor, shelves, seasons, slide) = (ShelfCursor(), [:], [:], 0)
            (tab, orders) = (nil, [:])
        }
        .alert("My List could not be changed. Try again.", isPresented: $listFailed) {}
        // The showcase turns by itself until the keyboard takes over.
        .task(id: "\(content.showcase?.id ?? "") \(usingKeys) \(takesKeys)") {
            guard content.showcase != nil, takesKeys, !usingKeys, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { withAnimation(.easeInOut(duration: 0.6)) { slide += 1 } }
            }
        }
    }

    private func tabPicker(_ content: PageContent) -> some View {
        Picker("Show", selection: Binding(get: { content.tab ?? "" }, set: { tab = $0 })) {
            ForEach(content.tabs) { Text(name(of: $0)).tag($0.id) }
        }
        .modifier(ShelfPicker(selected: usingKeys && map(of: content).target(at: cursor) == .tabs))
        .padding(.horizontal, Shelf.margin)
    }

    /// The service names tabs in English. The one with all of a genre is called after its order there.
    private func name(of tab: CatalogPage.Tab) -> String {
        tab.title == "A-Z" ? String(localized: "All") : Bundle.main.localizedString(forKey: tab.title, value: nil, table: nil)
    }

    /// A showcase title can be played at once only when the service says what that would play.
    private func playable(_ item: CatalogItem) -> Bool {
        isTitlePage || item.editID != nil
    }

    private func start(_ item: CatalogItem) {
        if playable(item) { model.playback.play(item, route: route) } else { model.open(item) }
    }

    private func hero(_ item: CatalogItem, in content: PageContent) -> some View {
        let own = isTitlePage
        return HeroView(item: item, height: min(max(size.height * 0.74, 420), 760),
                        selected: usingKeys && cursor.row == 0,
                        primary: playable(item) ? "Watch" : "Open",
                        play: { start(item) },
                        secondary: own ? "View on Website" : "Details",
                        saved: own ? model.isSaved(item) : nil,
                        toggleSaved: { Task { if await !model.toggleSaved(item) { listFailed = true } } },
                        more: { if own { model.openSite(item.route ?? route ?? "/") } else { model.open(item) } },
                        position: content.showcase.map { rail in
                            (slide % rail.items.count, rail.items.count, { index in withAnimation { slide = index } })
                        })
    }

    private func handle(_ key: KeyEquivalent, scroll: ScrollViewProxy) -> KeyPress.Result {
        if key == .escape {
            guard let back else { return .ignored }
            back()
            return .handled
        }
        let content = content
        let map = map(of: content)
        guard usingKeys, map.lines.indices.contains(cursor.row) else {
            // The first press only shows where the keyboard is.
            usingKeys = true
            return .handled
        }
        if key == .return {
            switch map.target(at: cursor) {
            case .featured: content.featured(slide: slide).map(start)
            case .card(let railID, let index): (shelves[railID]?[index]).map(model.open)
            case .tabs, .seasons, .order, nil: break
            }
            return .handled
        }
        let direction: ShelfCursor.Direction = switch key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        default: .right
        }
        if let showcase = content.showcase, cursor.row == 0, direction == .left || direction == .right {
            let step = direction == .left ? showcase.items.count - 1 : 1
            withAnimation { slide = (slide + step) % showcase.items.count }
            return .handled
        }
        if case .seasons(let railID) = map.target(at: cursor), direction == .left || direction == .right,
           let rail = content.rails.first(where: { $0.id == railID }), let picker = rail.seasons {
            seasons[railID] = picker.neighbour(of: season(of: rail), step: direction == .left ? -1 : 1)
            return .handled
        }
        if direction == .left || direction == .right {
            let step = direction == .left ? -1 : 1
            switch map.target(at: cursor) {
            case .tabs:
                tab = content.neighbour(step: step)
                return .handled
            case .order(let railID):
                orders[railID] = (orders[railID] ?? .title).neighbour(step: step)
                return .handled
            default: break
            }
        }
        let row = cursor.row
        cursor.move(direction, counts: map.counts)
        if cursor.row != row {
            withAnimation { scroll.scrollTo(anchor(of: map.lines[cursor.row]), anchor: .center) }
        }
        return .handled
    }
}
