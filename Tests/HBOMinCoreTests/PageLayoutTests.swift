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

@Test func findsTheCardUnderTheCursor() {
    let map = ShelfMap(hasFeatured: true, railIDs: ["r1", "loading", "empty"], cardCounts: ["r1": 3, "empty": 0],
                       columns: nil)
    #expect(map.counts == [1, 3, nil, 0])
    #expect(map.target(at: ShelfCursor(row: 0, column: 5)) == .featured)
    #expect(map.target(at: ShelfCursor(row: 1, column: 5)) == .card(railID: "r1", index: 2))
    for row in [2, 3, 4] { #expect(map.target(at: ShelfCursor(row: row)) == nil) }
}

@Test func splitsAGridIntoLines() {
    let map = ShelfMap(hasFeatured: false, railIDs: ["r"], cardCounts: ["r": 7], columns: 3)
    #expect(map.counts == [3, 3, 1])
    #expect(map.target(at: ShelfCursor(row: 1, column: 1)) == .card(railID: "r", index: 4))
    #expect(map.target(at: ShelfCursor(row: 2, column: 2)) == .card(railID: "r", index: 6))
}

@Test func seasonsHaveALineOfTheirOwnAboveTheEpisodes() {
    let map = ShelfMap(hasFeatured: true, railIDs: ["eps", "more"], withSeasons: ["eps"],
                       cardCounts: ["eps": 4, "more": 2], columns: nil)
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
