import Foundation
import Testing
@testable import HBOMinCore

private func item(_ id: String) -> CatalogItem { CatalogItem(id: id, kind: .movie, title: id) }

private let menuPage = CatalogPage(hero: item("promoted"), rails: [
    Rail(id: "show", items: [item("a"), item("b")], featured: true),
    Rail(id: "r1", items: [item("c")]),
])

@Test func menuPageTurnsThroughItsShowcaseAndThePromotedTitle() {
    let content = PageContent(page: menuPage, isTitlePage: false, grid: false)
    #expect(content.showcase?.items.map(\.id) == ["a", "b", "promoted"])
    #expect(content.rails.map(\.id) == ["r1"])
    #expect((0..<4).map { content.featured(slide: $0)?.id } == ["a", "b", "promoted", "a"])
}

@Test func titlePageAndGridKeepEveryRow() {
    let title = PageContent(page: menuPage, isTitlePage: true, grid: false)
    #expect(title.showcase == nil)
    #expect(title.featured(slide: 3)?.id == "promoted")
    #expect(title.rails.map(\.id) == ["show", "r1"])
    #expect(PageContent(page: menuPage, isTitlePage: false, grid: true).rails.count == 2)
    #expect(PageContent(page: nil, isTitlePage: false, grid: false).featured(slide: 0) == nil)
}

@Test func putsTheShowcaseFirstAmongTheRows() {
    let rows = PageContent(page: menuPage, isTitlePage: false, grid: false).rows(featured: "Featured")
    #expect(rows.map(\.id) == ["show", "r1"])
    #expect(rows[0].title == "Featured")
    #expect(rows[0].items.map(\.id) == ["a", "b", "promoted"])
    // A title promoted by itself is a row of one. One the page is about is not a row at all.
    let page = CatalogPage(hero: item("promoted"), rails: [Rail(id: "r1", items: [item("c")])])
    #expect(PageContent(page: page, isTitlePage: false, grid: false).rows(featured: "").map(\.items.count) == [1, 1])
    #expect(PageContent(page: page, isTitlePage: true, grid: false).rows(featured: "").map(\.id) == ["r1"])
    #expect(PageContent(page: nil, isTitlePage: false, grid: false).rows(featured: "").isEmpty)
}

@Test func findsTheCardUnderTheCursor() {
    let map = ShelfMap(hasFeatured: true, railIDs: ["r1", "loading", "empty"], cardCounts: ["r1": 3, "empty": 0])
    #expect(map.counts == [1, 3, nil, 0])
    #expect(map.target(at: ShelfCursor(row: 0, column: 5)) == .featured)
    #expect(map.target(at: ShelfCursor(row: 1, column: 5)) == .card(railID: "r1", index: 2))
    for row in [2, 3, 4] { #expect(map.target(at: ShelfCursor(row: row)) == nil) }
}

@Test func splitsAGridIntoLines() {
    let map = ShelfMap(hasFeatured: false, railIDs: ["r"], cardCounts: ["r": 7], columns: ["r": 3])
    #expect(map.counts == [3, 3, 1])
    #expect(map.target(at: ShelfCursor(row: 1, column: 1)) == .card(railID: "r", index: 4))
    #expect(map.target(at: ShelfCursor(row: 2, column: 2)) == .card(railID: "r", index: 6))
}

@Test func seasonsHaveALineOfTheirOwnAboveTheEpisodes() {
    let map = ShelfMap(hasFeatured: true, railIDs: ["eps", "more"], withSeasons: ["eps"],
                       cardCounts: ["eps": 4, "more": 2])
    #expect(map.counts == [1, 1, 4, 2])
    #expect(map.target(at: ShelfCursor(row: 1, column: 3)) == .seasons(railID: "eps"))
    #expect(map.target(at: ShelfCursor(row: 2, column: 3)) == .card(railID: "eps", index: 3))
}

@Test func stepsThroughSeasonsAndStopsAtTheEnds() {
    let options = ["1", "2", "3"].map { SeasonPicker.Option(id: $0, label: $0, parameter: $0) }
    let picker = SeasonPicker(collectionID: "c", mandatory: "", selected: "3", options: options)
    #expect(picker.neighbour(of: "2", step: -1) == "1")
    #expect(picker.neighbour(of: "1", step: -1) == "1")
    #expect(picker.neighbour(of: "3", step: 1) == "3")
    #expect(picker.neighbour(of: "gone", step: 1) == "3")
}

@Test func showsOneTabWhereThePageListsEverything() {
    let page = CatalogPage(tabs: [.init(id: "all", title: "A-Z"), .init(id: "films", title: "Movies")], rails: [
        Rail(id: "everything", items: [item("a")], isAlphabetical: true, tab: "all"),
        Rail(id: "films only", items: [item("a")], isAlphabetical: true, tab: "films"),
        Rail(id: "genres", items: [item("g")]),
    ])
    let first = PageContent(page: page, isTitlePage: false, grid: false)
    #expect(first.tab == "all")
    #expect(first.rails.map(\.id) == ["everything", "genres"])
    #expect(first.neighbour(step: 1) == "films")
    #expect(first.neighbour(step: -1) == "all")
    let second = PageContent(page: page, isTitlePage: false, grid: false, tab: "films")
    #expect(second.rails.map(\.id) == ["films only", "genres"])
    #expect(PageContent(page: page, isTitlePage: false, grid: false, tab: "gone").tab == "all")

    var short = page
    for index in short.rails.indices { short.rails[index].isAlphabetical = false }
    let whole = PageContent(page: short, isTitlePage: false, grid: false)
    #expect(whole.tabs.isEmpty)
    #expect(whole.rails.count == 3)
}

@Test func tabsAndSortingHaveLinesOfTheirOwn() {
    let map = ShelfMap(hasFeatured: false, hasTabs: true, railIDs: ["row", "all", "none"], withOrder: ["all", "none"],
                       cardCounts: ["row": 2, "all": 5, "none": 0], columns: ["all": 3])
    #expect(map.counts == [1, 2, 1, 3, 2, 0])
    #expect(map.target(at: ShelfCursor(row: 0)) == .tabs)
    #expect(map.target(at: ShelfCursor(row: 2)) == .order(railID: "all"))
    #expect(map.target(at: ShelfCursor(row: 4, column: 1)) == .card(railID: "all", index: 4))
}

@Test func sortsByDateWithTheNewestFirst() {
    var items = ["a", "b", "c", "d"].map(item)
    for (index, year) in [(0, 1.0), (1, 3.0), (3, 3.0)] { items[index].released = Date(timeIntervalSince1970: year) }
    #expect(ShelfOrder.title.sorted(items).map(\.id) == ["a", "b", "c", "d"])
    #expect(ShelfOrder.released.sorted(items).map(\.id) == ["b", "d", "a", "c"])
    // Titles still to come are not the newest ones yet.
    #expect(ShelfOrder.released.sorted(items, now: Date(timeIntervalSince1970: 2)).map(\.id) == ["a", "b", "c", "d"])
    #expect(ShelfOrder.title.neighbour(step: -1) == .title)
    #expect(ShelfOrder.title.neighbour(step: 1) == .released)
    #expect(ShelfOrder.added.neighbour(step: 1) == .added)
}
