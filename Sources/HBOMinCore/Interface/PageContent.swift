/// Which parts of a catalog page are shown where.
public struct PageContent: Equatable, Sendable {
    /// The row shown large, one title at a time, when the page is not about a single title.
    public let showcase: Rail?
    /// The rows of cards under it.
    public let rails: [Rail]
    private let hero: CatalogItem?

    /// `isTitlePage` tells a page about its featured title from a menu page that only picked one out.
    public init(page: CatalogPage?, isTitlePage: Bool, grid: Bool) {
        hero = page?.hero
        let all = page?.rails ?? []
        guard !grid, !isTitlePage, var first = all.first, first.featured, !first.items.isEmpty else {
            (showcase, rails) = (nil, all)
            return
        }
        // A menu page may also promote one title apart from the row. It joins at the end.
        if let hero, !first.items.contains(where: { $0.id == hero.id }) {
            first.items.append(hero)
        }
        (showcase, rails) = (first, Array(all.dropFirst()))
    }

    /// The title shown large after the showcase has moved on `slide` times.
    public func featured(slide: Int) -> CatalogItem? {
        showcase.map { $0.items[slide % $0.items.count] } ?? hero
    }
}
