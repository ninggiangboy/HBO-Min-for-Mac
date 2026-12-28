import HBOMinCore
import SwiftUI

/// One sideways row of cards, with arrows at its ends while the pointer is over it.
struct CardStrip<Cards: View>: View {
    let items: [CatalogItem]
    let selected: Int?
    @ViewBuilder let cards: Cards

    private struct Extent: Equatable {
        var offset = 0.0, visible = 0.0, content = 0.0
        var hasEarlier: Bool { offset > 4 }
        var hasLater: Bool { offset + visible < content - 4 }
    }

    @State private var extent = Extent()
    @State private var position = ScrollPosition()
    @State private var hovered = false

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Shelf.spacing) { cards }
                    // Room for the chosen card to grow.
                    .padding(.horizontal, Shelf.margin)
                    .padding(.vertical, 12)
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: Extent.self) { geometry in
                Extent(offset: geometry.contentOffset.x + geometry.contentInsets.leading,
                       visible: geometry.containerSize.width - geometry.contentInsets.leading
                           - geometry.contentInsets.trailing,
                       content: geometry.contentSize.width)
            } action: { _, new in extent = new }
            .onChange(of: selected) {
                if let selected, items.indices.contains(selected) {
                    withAnimation { scroll.scrollTo(items[selected].id) }
                }
            }
        }
        .overlay(alignment: .leading) { arrow("Scroll Back", "chevron.left", shown: extent.hasEarlier, by: -1) }
        .overlay(alignment: .trailing) { arrow("Scroll Forward", "chevron.right", shown: extent.hasLater, by: 1) }
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { hovered = inside } }
    }

    @ViewBuilder private func arrow(_ name: LocalizedStringKey, _ icon: String, shown: Bool, by direction: Double) -> some View {
        if hovered && shown {
            Button { turn(direction) } label: {
                Image(systemName: icon).font(.title3.weight(.semibold)).frame(width: 22, height: 34)
            }
            .buttonStyle(.glass)
            .tint(.clear)
            .buttonBorderShape(.capsule)
            .accessibilityLabel(name)
            .help(name)
            .padding(.horizontal, 6)
            .transition(.opacity)
        }
    }

    /// Moves by as many whole cards as fit, so a card is never left cut off at the start.
    private func turn(_ direction: Double) {
        guard let first = items.first else { return }
        let step = Card.width(of: first) + Shelf.spacing
        let whole = max(1, ((extent.visible - Shelf.margin) / step).rounded(.down))
        let target = ((extent.offset / step).rounded() + direction * whole) * step
        withAnimation(.smooth) {
            position.scrollTo(x: min(max(target, 0), max(extent.content - extent.visible, 0)))
        }
    }
}
