import HBOMinCore
import SwiftUI

/// One row of cards, or a grid of them. Loads its own cards when the page left them out.
struct RailView: View {
    let rail: Rail
    let grid: Bool
    /// Index of the card chosen with the keyboard, when it is in this row.
    let selected: Int?
    /// The season on show, when the row offers several.
    let season: String
    /// True while the keyboard is on the choice of season.
    let choosesSeason: Bool
    let chooseSeason: (String) -> Void
    /// How the cards are sorted, when the row is a list of everything.
    let order: ShelfOrder
    /// True while the keyboard is on the choice of order.
    let choosesOrder: Bool
    let chooseOrder: (ShelfOrder) -> Void
    let report: ([CatalogItem]?) -> Void

    @Environment(AppModel.self) private var model
    @State private var episodes: [CatalogItem]?
    @State private var loaded: Rail?
    /// The whole row in each order the service does not offer, once one of them is asked for.
    @State private var sorted: [ShelfOrder: [CatalogItem]] = [:]
    @State private var sortingFailed = false
    /// Later answers of a long row, by their number, read as the viewer gets near the end.
    @State private var pages: [Int: [CatalogItem]] = [:]
    /// The last answer asked for so far.
    @State private var wanted = 1
    /// What `model.libraryVersion` was when `pages` was read.
    @State private var pagesVersion = 0

    private struct Reading: Equatable { var wanted, version, count: Int }

    private var title: String? { loaded?.title ?? rail.title }
    /// The row as it was last read, with everything needed to ask for more of it.
    private var source: Rail {
        guard var source = loaded else { return rail }
        if source.id == rail.id { source.inherit(rail) }
        return source
    }
    private var items: [CatalogItem] {
        if let episodes { return episodes }
        if order != .title { return sorted[order] ?? [] }
        let first = loaded?.items ?? rail.items
        guard !pages.isEmpty else { return first }
        var seen = Set<String>()
        // The service may repeat an item when the row changed between two answers.
        return (first + pages.sorted { $0.key < $1.key }.flatMap(\.value)).filter { seen.insert($0.id).inserted }
    }
    private var isEmpty: Bool { rail.deferred != nil && loaded?.items.isEmpty == true }
    private var isLoading: Bool {
        order == .title ? items.isEmpty && rail.deferred != nil && loaded == nil : sorted[order] == nil
    }

    /// Names for scrolling to parts of a grid. The same title can also be in another row of the page.
    static func headerID(_ railID: String) -> String { "header \(railID)" }
    static func cardID(_ item: CatalogItem, in railID: String) -> String { "\(railID) \(item.id)" }

    var body: some View {
        Group {
            if !isEmpty { row }
        }
        .onChange(of: items, initial: true) { report(isLoading ? nil : items) }
        .onChange(of: isEmpty) { if isEmpty { report([]) } }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                if rail.isAlphabetical {
                    Picker("Sort By", selection: Binding(get: { order }, set: { chooseOrder($0) })) {
                        ForEach(ShelfOrder.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    .modifier(ShelfPicker(selected: choosesOrder))
                } else if let title {
                    Text(title).font(.title2.bold())
                }
                if let picker = rail.seasons {
                    Picker("Season", selection: Binding(get: { season }, set: { chooseSeason($0) })) {
                        ForEach(picker.options) { Text($0.label).tag($0.id) }
                    }
                    .modifier(ShelfPicker(selected: choosesSeason))
                }
            }
            .padding(.horizontal, Shelf.margin)
            .id(Self.headerID(rail.id))
            if items.isEmpty && (rail.deferred != nil || isLoading) {
                // Holds the row's height so rows further down stay unloaded.
                ProgressView().frame(maxWidth: .infinity, minHeight: 180)
            } else if grid {
                let width = items.first.map(Card.width) ?? Card.posterWidth
                LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: Shelf.spacing, alignment: .leading)],
                          spacing: 24) { cards }
                    .padding(.horizontal, Shelf.margin)
                    .padding(.top, 8)
            } else {
                CardStrip(items: items, selected: selected) { cards }
            }
        }
        .task(id: model.libraryVersion) {
            guard let path = rail.deferred else { return }
            do {
                let page = try await model.catalog.page(path)
                loaded = page.rails.first ?? rail
            } catch is CancellationError {
            } catch {
                loaded = loaded ?? rail
            }
        }
        .task(id: "\(season) \(model.libraryVersion)") {
            guard let picker = rail.seasons, let option = picker.options.first(where: { $0.id == season })
            else { return }
            // The page itself holds only the start of a long season.
            let isOnPage = season == picker.selected && !rail.items.isEmpty
            if isOnPage && rail.pageCount <= 1 {
                episodes = nil
                return
            }
            let items = try? await model.catalog.episodes(of: option, in: picker)
            if !Task.isCancelled { episodes = items ?? (isOnPage ? nil : []) }
        }
        .task(id: "\(order != .title) \(model.libraryVersion)") {
            guard order != .title else { return }
            do {
                let all = try await model.catalog.everything(in: source)
                sorted = Dictionary(uniqueKeysWithValues: ShelfOrder.allCases.map { ($0, $0.sorted(all)) })
            } catch {
                // What was read before stays when it cannot be read again.
                guard !Task.isCancelled, sorted.isEmpty else { return }
                chooseOrder(.title)
                sortingFailed = true
            }
        }
        .alert("The list could not be sorted. Try again.", isPresented: $sortingFailed) {}
        .task(id: Reading(wanted: wanted, version: model.libraryVersion, count: source.pageCount)) { await readPages() }
    }

    /// Asks for one more answer once a card near the end is on show.
    private func readOn(from index: Int) {
        // Seasons are read whole instead.
        guard rail.seasons == nil, order == .title, index >= items.count - 8, wanted < source.pageCount,
              pages.count == wanted - 1 else { return }
        wanted += 1
    }

    /// Reads the answers that are missing, or all of them again after the library has changed.
    private func readPages() async {
        guard wanted > 1, rail.seasons == nil else { return }
        let source = source
        let version = model.libraryVersion
        let isStale = version != pagesVersion && !pages.isEmpty
        var read = isStale ? [:] : pages
        let last = min(wanted, source.pageCount)
        for number in stride(from: 2, through: last, by: 1) where read[number] == nil {
            let more = try? await model.catalog.items(of: source, page: number)
            guard !Task.isCancelled else { return }
            // Cards already on show stay when they cannot be read again.
            guard let more else {
                if isStale { read = pages }
                break
            }
            read[number] = more
        }
        let (before, hasMore) = (items.count, read.count > pages.count)
        (pages, pagesVersion) = (read, version)
        // After a failure, the next card to come into view asks again.
        wanted = pages.count + 1
        // An answer with nothing new brings no card into view that would ask for the rest.
        if hasMore, items.count == before, wanted < source.pageCount { wanted += 1 }
    }

    private var cards: some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            Button { model.open(item) } label: {
                Card(item: model.playback.history.applied(to: item), selected: index == selected)
            }
            .buttonStyle(.plain)
            // A strip scrolls to its own cards.
            .id(grid ? Self.cardID(item, in: rail.id) : item.id)
            .onAppear { readOn(from: index) }
        }
    }
}

/// The look of a choice above cards: seasons, tabs or sorting.
struct ShelfPicker: ViewModifier {
    /// True while the keyboard is on it.
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .pickerStyle(.menu)
            .labelsHidden()
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .fixedSize()
            .overlay {
                if selected { Capsule().stroke(.tint, lineWidth: 3).padding(-4) }
            }
    }
}

private extension ShelfOrder {
    var name: LocalizedStringKey {
        switch self {
        case .title: "A–Z"
        case .released: "Newest Releases"
        case .added: "Recently Added"
        }
    }
}
