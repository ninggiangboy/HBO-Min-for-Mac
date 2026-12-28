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
    let report: ([CatalogItem]?) -> Void

    @Environment(AppModel.self) private var model
    @State private var episodes: [CatalogItem]?
    @State private var loaded: Rail?

    private var title: String? { loaded?.title ?? rail.title }
    private var items: [CatalogItem] { episodes ?? loaded?.items ?? rail.items }
    private var isEmpty: Bool { rail.deferred != nil && loaded?.items.isEmpty == true }
    private var isLoading: Bool { items.isEmpty && rail.deferred != nil && loaded == nil }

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
                if let title { Text(title).font(.title2.bold()) }
                if let picker = rail.seasons {
                    Picker("Season", selection: Binding(get: { season }, set: { chooseSeason($0) })) {
                        ForEach(picker.options) { Text($0.label).tag($0.id) }
                    }
                    .labelsHidden()
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .fixedSize()
                    .overlay {
                        if choosesSeason { Capsule().stroke(.tint, lineWidth: 3).padding(-4) }
                    }
                }
            }
            .padding(.horizontal, Shelf.margin)
            if items.isEmpty && rail.deferred != nil {
                // Holds the row's height so rows further down stay unloaded.
                ProgressView().frame(maxWidth: .infinity, minHeight: 180)
            } else if grid {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Card.posterWidth), spacing: Shelf.spacing)],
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
            if season == picker.selected && !rail.items.isEmpty {
                episodes = nil
                return
            }
            let page = try? await model.catalog.page(CatalogPath.season(picker, option: option))
            if !Task.isCancelled { episodes = page?.rails.first?.items ?? [] }
        }
    }

    private var cards: some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            Button { model.open(item) } label: { Card(item: item, selected: index == selected) }
                .buttonStyle(.plain)
                .id(item.id)
        }
    }
}
