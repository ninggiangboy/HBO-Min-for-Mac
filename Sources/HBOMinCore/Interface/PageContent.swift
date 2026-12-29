/// Which parts of a catalog page are shown where.
public struct PageContent: Equatable, Sendable {
    /// The row shown large, one title at a time, when the page is not about a single title.
    public let showcase: Rail?
    /// The parts of the page to choose from, or none when it is shown whole.
    public let tabs: [CatalogPage.Tab]
    /// The tab on show.
    public let tab: String?
    /// The rows of cards under it.
    public let rails: [Rail]
    private let hero: CatalogItem?
    /// True for a page about its featured title, which then is no card among others.
    private let isAboutHero: Bool

    /// `isTitlePage` tells a page about its featured title from a menu page that only picked one out.
    /// `tab` is the one the viewer chose, if any.
    public init(page: CatalogPage?, isTitlePage: Bool, grid: Bool, tab: String? = nil) {
        hero = page?.hero
        isAboutHero = isTitlePage
        var all = page?.rails ?? []
        // Tabs are for pages that list everything. Others are short enough to show whole.
        let tabs = all.contains(where: \.isAlphabetical) ? page?.tabs ?? [] : []
        self.tabs = tabs.count > 1 ? tabs : []
        let shown = (self.tabs.first { $0.id == tab } ?? self.tabs.first)?.id
        self.tab = shown
        if let shown { all.removeAll { $0.tab != nil && $0.tab != shown } }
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

    /// Every row of cards, where what a Mac page shows large comes first as a row called `title`.
    public func rows(featured title: String) -> [Rail] {
        guard !isAboutHero, var first = showcase ?? hero.map({ Rail(id: "featured", items: [$0]) }) else { return rails }
        first.title = title
        return [first] + rails
    }

    /// The tab `step` places from the one on show, or that one again at either end.
    public func neighbour(step: Int) -> String? {
        guard let index = tabs.firstIndex(where: { $0.id == tab }) else { return nil }
        return tabs[min(max(index + step, 0), tabs.count - 1)].id
    }

    /// The title shown large after the showcase has moved on `slide` times.
    public func featured(slide: Int) -> CatalogItem? {
        showcase.map { $0.items[slide % $0.items.count] } ?? hero
    }
}
