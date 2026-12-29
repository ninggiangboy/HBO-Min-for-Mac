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
    @State private var feed = RailFeed()
    @State private var sortingFailed = false

    private var items: [CatalogItem] { feed.items(of: rail, order: order) }
    private var isEmpty: Bool { feed.isEmpty(rail) }
    private var isLoading: Bool { feed.isLoading(rail, order: order) }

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
                } else if let title = feed.title(of: rail) {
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
        .modifier(RailLoading(rail: rail, feed: feed, season: season, order: order) {
            chooseOrder(.title)
            sortingFailed = true
        })
        .alert("The list could not be sorted. Try again.", isPresented: $sortingFailed) {}
    }

    private var cards: some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            Button { model.open(item) } label: {
                Card(item: model.playback.history.applied(to: item), selected: index == selected)
            }
            .buttonStyle(.plain)
            // A strip scrolls to its own cards.
            .id(grid ? Self.cardID(item, in: rail.id) : item.id)
            .onAppear { feed.readOn(from: index, of: rail, order: order) }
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
