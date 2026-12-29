import HBOMinCore
import SwiftUI

/// The cards of one row as they are read: its first answer, later ones, a whole season or the whole
/// row in another order. Kept apart from how the row looks, which differs between the Mac and TV mode.
@MainActor @Observable
final class RailFeed {
    private var episodes: [CatalogItem]?
    private var loaded: Rail?
    /// The whole row in each order the service does not offer, once one of them is asked for.
    private var sorted: [ShelfOrder: [CatalogItem]] = [:]
    /// Later answers of a long row, by their number, read as the viewer gets near the end.
    private var pages: [Int: [CatalogItem]] = [:]
    /// The last answer asked for so far.
    private(set) var wanted = 1
    /// What the library's version was when `pages` was read.
    @ObservationIgnored private var pagesVersion = 0

    func title(of rail: Rail) -> String? { loaded?.title ?? rail.title }

    /// The row as it was last read, with everything needed to ask for more of it.
    func source(of rail: Rail) -> Rail {
        guard var source = loaded else { return rail }
        if source.id == rail.id { source.inherit(rail) }
        return source
    }

    func items(of rail: Rail, order: ShelfOrder) -> [CatalogItem] {
        if let episodes { return episodes }
        if order != .title { return sorted[order] ?? [] }
        let first = loaded?.items ?? rail.items
        guard !pages.isEmpty else { return first }
        var seen = Set<String>()
        // The service may repeat an item when the row changed between two answers.
        return (first + pages.sorted { $0.key < $1.key }.flatMap(\.value)).filter { seen.insert($0.id).inserted }
    }

    /// True for a row that turned out to have nothing in it.
    func isEmpty(_ rail: Rail) -> Bool { rail.deferred != nil && loaded?.items.isEmpty == true }

    func isLoading(_ rail: Rail, order: ShelfOrder) -> Bool {
        order == .title ? items(of: rail, order: order).isEmpty && rail.deferred != nil && loaded == nil
            : sorted[order] == nil
    }

    /// Reads a row the page answer left out.
    fileprivate func load(_ rail: Rail, from catalog: CatalogClient) async {
        guard let path = rail.deferred else { return }
        do {
            let page = try await catalog.page(path)
            loaded = page.rails.first ?? rail
        } catch is CancellationError {
        } catch {
            loaded = loaded ?? rail
        }
    }

    fileprivate func loadSeason(_ season: String, of rail: Rail, from catalog: CatalogClient) async {
        guard let picker = rail.seasons, let option = picker.options.first(where: { $0.id == season })
        else { return }
        // The page itself holds only the start of a long season.
        let isOnPage = season == picker.selected && !rail.items.isEmpty
        if isOnPage && rail.pageCount <= 1 {
            episodes = nil
            return
        }
        let items = try? await catalog.episodes(of: option, in: picker)
        if !Task.isCancelled { episodes = items ?? (isOnPage ? nil : []) }
    }

    /// Reads the whole row to sort it. False when that failed and there is nothing sorted to show.
    fileprivate func loadSorted(_ rail: Rail, from catalog: CatalogClient) async -> Bool {
        do {
            let all = try await catalog.everything(in: source(of: rail))
            sorted = Dictionary(uniqueKeysWithValues: ShelfOrder.allCases.map { ($0, $0.sorted(all)) })
            return true
        } catch {
            // What was read before stays when it cannot be read again.
            return Task.isCancelled || !sorted.isEmpty
        }
    }

    /// Asks for one more answer once a card near the end is on show.
    func readOn(from index: Int, of rail: Rail, order: ShelfOrder) {
        // Seasons are read whole instead.
        guard rail.seasons == nil, order == .title, index >= items(of: rail, order: order).count - 8,
              wanted < source(of: rail).pageCount, pages.count == wanted - 1 else { return }
        wanted += 1
    }

    /// Reads the answers that are missing, or all of them again after the library has changed.
    fileprivate func readPages(of rail: Rail, order: ShelfOrder, version: Int, from catalog: CatalogClient) async {
        guard wanted > 1, rail.seasons == nil else { return }
        let source = source(of: rail)
        let isStale = version != pagesVersion && !pages.isEmpty
        var read = isStale ? [:] : pages
        let last = min(wanted, source.pageCount)
        for number in stride(from: 2, through: last, by: 1) where read[number] == nil {
            let more = try? await catalog.items(of: source, page: number)
            guard !Task.isCancelled else { return }
            // Cards already on show stay when they cannot be read again.
            guard let more else {
                if isStale { read = pages }
                break
            }
            read[number] = more
        }
        let (before, hasMore) = (items(of: rail, order: order).count, read.count > pages.count)
        (pages, pagesVersion) = (read, version)
        // After a failure, the next card to come into view asks again.
        wanted = pages.count + 1
        // An answer with nothing new brings no card into view that would ask for the rest.
        if hasMore, items(of: rail, order: order).count == before, wanted < source.pageCount { wanted += 1 }
    }
}

/// Reads a row's cards while it is on show, and again whenever something it depends on changes.
struct RailLoading: ViewModifier {
    let rail: Rail
    let feed: RailFeed
    /// The season on show, when the row offers several.
    let season: String
    let order: ShelfOrder
    /// Called when the row could not be sorted, so that it goes back to the order it had.
    let sortingFailed: () -> Void

    @Environment(AppModel.self) private var model

    private struct Reading: Equatable { var wanted, version, count: Int }

    func body(content: Content) -> some View {
        content
            .task(id: model.libraryVersion) { await feed.load(rail, from: model.catalog) }
            .task(id: "\(season) \(model.libraryVersion)") {
                await feed.loadSeason(season, of: rail, from: model.catalog)
            }
            .task(id: "\(order != .title) \(model.libraryVersion)") {
                guard order != .title else { return }
                if await !feed.loadSorted(rail, from: model.catalog) { sortingFailed() }
            }
            .task(id: Reading(wanted: feed.wanted, version: model.libraryVersion, count: feed.source(of: rail).pageCount)) {
                await feed.readPages(of: rail, order: order, version: model.libraryVersion, from: model.catalog)
            }
    }
}

extension ShelfOrder {
    var name: LocalizedStringKey {
        switch self {
        case .title: "A–Z"
        case .released: "Newest Releases"
        case .added: "Recently Added"
        }
    }
}
