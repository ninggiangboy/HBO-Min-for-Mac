import HBOMinCore
import SwiftUI

/// A page of the catalog: what is chosen fills the screen, over the rows it is chosen from.
struct TVPageView: View {
    let page: TVPage
    /// False while the menu is open, when nothing on the page is chosen.
    let isFront: Bool
    /// How many cards fit beside each other in a grid.
    let columns: Int

    @Environment(AppModel.self) private var model
    @Environment(\.tvUnit) private var unit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let lines = page.lines
        let chosen = page.chosen
        ZStack(alignment: .topLeading) {
            if !page.isList { TVBackdrop(url: picture) }
            VStack(alignment: .leading, spacing: 0) {
                header(lines, chosen)
                rows(lines, chosen)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: columns, initial: true) { page.columns = columns }
        .task(id: "\(page.path ?? "") \(page.attempt) \(model.libraryVersion)") { await page.load() }
        .task(id: page.text) { if page.isSearch { await page.submit() } }
    }

    private var picture: URL? {
        let item = page.subject ?? page.chosenCard
        return item?.landscape ?? item?.poster
    }

    // MARK: Header

    @ViewBuilder private func header(_ lines: [TVPage.Line], _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        if page.isSearch {
            search(lines, chosen).padding(.top, 70 * unit).padding(.bottom, 20 * unit)
        } else if page.isList {
            Text(page.heading)
                .tvFont(56, .bold)
                .padding(.leading, TVSize.margin * unit)
                .padding(.top, 64 * unit)
                .padding(.bottom, 16 * unit)
        } else {
            VStack(alignment: .leading, spacing: 18 * unit) {
                details
                if let line = lines.first(where: { $0.kind == .buttons }) {
                    HStack(spacing: 24 * unit) { buttons(line, chosen) }.padding(.top, 14 * unit)
                }
            }
            .padding(.leading, TVSize.margin * unit)
            .padding(.top, 90 * unit)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// About the page's own title, and the episode chosen on it, or else about the card chosen.
    @ViewBuilder private var details: some View {
        let episode = page.subject == nil ? nil : page.chosenCard.flatMap { $0.kind == .video ? $0 : nil }
        if let item = page.subject ?? page.chosenCard {
            Text(item.title).tvFont(76, .bold).lineLimit(2).minimumScaleFactor(0.6)
            if let episode {
                Text(episode.episodeNumber.map { "\($0). \(episode.title)" } ?? episode.title).tvFont(30, .semibold).lineLimit(1)
            } else {
                Text(facts(about: item)).tvFont(30, .medium).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
            if let summary = episode?.summary ?? item.summary {
                Text(summary).tvFont(30).foregroundStyle(.white.opacity(0.9)).lineLimit(3)
                    .frame(maxWidth: 1050 * unit, alignment: .leading)
            }
        } else if !page.heading.isEmpty {
            Text(page.heading).tvFont(76, .bold)
        }
    }

    private func facts(about item: CatalogItem) -> String {
        let kind: String? = switch item.kind {
        case .movie: String(localized: "Movie")
        case .series: String(localized: "Series")
        case .video, .page: nil
        }
        let year = item.released.map { $0.formatted(.dateTime.year()) }
        return [item.subtitle ?? kind, year].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private func buttons(_ line: TVPage.Line, _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        if let subject = page.subject {
            let column = column(on: line, chosen)
            let isStarted = (subject.progress ?? 0) > 0 && (subject.progress ?? 0) < 1
            TVPill(label: Text(isStarted ? "Resume" : "Watch"), icon: "play.fill", isChosen: column == 0) { page.choose(line, 0) }
            if let saved = model.isSaved(subject) {
                TVPill(label: Text(saved ? "In My List" : "Add to My List"), icon: saved ? "checkmark" : "plus",
                       isChosen: column == 1) { page.choose(line, 1) }
            }
        }
    }

    private func search(_ lines: [TVPage.Line], _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        VStack(alignment: .leading, spacing: 10 * unit) {
            HStack(spacing: 20 * unit) {
                Image(systemName: "magnifyingglass").opacity(0.6)
                if page.text.isEmpty { Text("Movie or series title").opacity(0.5) } else { Text(page.text) }
            }
            .tvFont(48, .medium)
            .lineLimit(1)
            .frame(height: 80 * unit)
            .padding(.bottom, 16 * unit)
            ForEach(Array(TVPage.keyboard.enumerated()), id: \.offset) { row, keys in
                HStack(spacing: 10 * unit) {
                    ForEach(Array(keys.enumerated()), id: \.element) { index, key in
                        let line = lines[row]
                        self.key(key, isChosen: column(on: line, chosen) == index) { page.choose(line, index) }
                    }
                }
            }
        }
        .padding(.leading, TVSize.margin * unit)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func key(_ key: TVPage.Key, isChosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                switch key {
                case .character(let character): Text(character)
                case .space: Image(systemName: "space").accessibilityLabel("Space")
                case .delete: Image(systemName: "delete.left").accessibilityLabel("Delete")
                }
            }
            .tvFont(34, isChosen ? .bold : .regular)
            .foregroundStyle(isChosen ? .black : .white)
            .frame(width: 84 * unit, height: 78 * unit)
            .background(isChosen ? .white : .white.opacity(0.12), in: .rect(cornerRadius: 12 * unit))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .scaleEffect(isChosen && !reduceMotion ? 1.1 : 1)
    }

    // MARK: Rows

    /// One part of the page, which comes to the top when something in it is chosen.
    private struct Block: Identifiable {
        enum Kind { case tabs(TVPage.Line), row(Rail), gridTop(Rail), gridLine(Rail, TVPage.Line) }

        var id: String
        var kind: Kind
        var lines: [TVPage.Line]
        /// Where it is, in points from the top of the first one.
        var top: CGFloat = 0
        var height: CGFloat
    }

    private func blocks(_ lines: [TVPage.Line]) -> [Block] {
        var blocks: [Block] = []
        var top = 20 * unit
        func add(_ id: String, _ kind: Block.Kind, _ lines: [TVPage.Line], parts: [CGFloat]) {
            let height = (parts.reduce(0, +) + TVSize.gap * CGFloat(max(parts.count - 1, 0))) * unit
            blocks.append(Block(id: id, kind: kind, lines: lines, top: top, height: height))
            top += height + TVSize.rowGap * unit
        }
        if let line = lines.first(where: { $0.kind == .tabs }) { add("tabs", .tabs(line), [line], parts: [TVSize.pills]) }
        for rail in page.rails {
            let lines = lines.filter { $0.railID == rail.id }
            let cards = lines.filter { $0.kind == .cards }
            // A row that turned out to be empty is not shown at all.
            guard cards.contains(where: { $0.focus.count != 0 }) else { continue }
            let choices = lines.filter { $0.kind != .cards }
            let above = (page.heading(of: rail) == nil ? [] : [TVSize.heading]) + choices.map { _ in TVSize.pills }
            if page.isGrid(rail) {
                let isLoading = cards.contains { $0.focus.count == nil }
                if isLoading || !above.isEmpty {
                    add("top \(rail.id)", .gridTop(rail), isLoading ? lines : choices, parts: above + (isLoading ? [TVSize.cards] : []))
                }
                if !isLoading { cards.forEach { add($0.focus.id, .gridLine(rail, $0), [$0], parts: [TVSize.cards]) } }
            } else {
                add(rail.id, .row(rail), lines, parts: above + [TVSize.cards])
            }
        }
        return blocks
    }

    private func rows(_ lines: [TVPage.Line], _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        GeometryReader { proxy in
            let blocks = blocks(lines)
            // Choosing something above the rows leaves them at their start.
            let block = blocks.first { $0.lines.contains { $0.focus.id == chosen?.line.focus.id } }
            // A long list ends with the screen. Elsewhere the last row still comes to where the others do.
            let end = page.isList ? max((blocks.last.map { $0.top + $0.height } ?? 0) + 40 * unit - proxy.size.height, 0) : .infinity
            let offset = min(max((block?.top ?? 0) - 20 * unit, 0), end)
            let near = (offset - proxy.size.height)...(offset + 2 * proxy.size.height)
            ZStack(alignment: .topLeading) {
                ForEach(blocks.filter { $0.top + $0.height > near.lowerBound && $0.top < near.upperBound }) { block in
                    view(of: block, chosen)
                        .frame(width: proxy.size.width, height: block.height, alignment: .topLeading)
                        .offset(y: block.top)
                }
            }
            .offset(y: -offset)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: offset)
        }
        .frame(height: page.isList ? nil : TVSize.rows * unit)
        .clipped()
        .overlay { message(lines, chosen) }
        // The lines of a grid come and go, so something that stays reads its cards.
        .background {
            ForEach(page.rails.filter(page.isGrid)) { rail in
                Color.clear.modifier(TVFeeding(page: page, rail: rail)).id(rail.id)
            }
        }
    }

    @ViewBuilder private func view(of block: Block, _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        switch block.kind {
        case .tabs(let line): tabs(line, chosen)
        case .row(let rail):
            VStack(alignment: .leading, spacing: TVSize.gap * unit) {
                top(of: rail, block.lines, chosen)
                if let line = block.lines.first(where: { $0.kind == .cards }) {
                    let items = page.cards(of: rail)
                    if items.isEmpty {
                        waiting
                    } else {
                        TVCards(items: items, first: page.place.column(in: line.focus), columns: columns) { index, item in
                            card(item, on: line, index, of: rail, chosen)
                        }
                    }
                }
            }
            .modifier(TVFeeding(page: page, rail: rail))
        case .gridTop(let rail):
            VStack(alignment: .leading, spacing: TVSize.gap * unit) {
                top(of: rail, block.lines, chosen)
                if block.lines.contains(where: { $0.kind == .cards }) { waiting }
            }
        case .gridLine(let rail, let line):
            let items = page.cards(of: rail).dropFirst(line.offset).prefix(line.focus.count ?? 0)
            TVCards(items: Array(items), first: 0, columns: columns) { index, item in
                card(item, on: line, index, of: rail, chosen)
            }
        }
    }

    private var waiting: some View {
        ProgressView().frame(maxWidth: .infinity).frame(height: TVSize.cards * unit)
    }

    /// The name of a row and the choices it offers.
    @ViewBuilder private func top(of rail: Rail, _ lines: [TVPage.Line], _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        if let heading = page.heading(of: rail) {
            Text(heading)
                .tvFont(30, .semibold)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .frame(height: TVSize.heading * unit)
                .padding(.leading, TVSize.margin * unit)
        }
        ForEach(lines.filter { $0.kind != .cards }, id: \.focus.id) { line in
            if line.kind == .seasons, let options = rail.seasons?.options {
                pills(line, options.map { Text($0.label) }, current: options.firstIndex { $0.id == page.season(of: rail) }, chosen)
            } else if line.kind == .order {
                pills(line, ShelfOrder.allCases.map { Text($0.name) }, current: ShelfOrder.allCases.firstIndex(of: page.order(of: rail)), chosen)
            }
        }
    }

    private func card(_ item: CatalogItem, on line: TVPage.Line, _ index: Int, of rail: Rail,
                      _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        TVCard(item: model.playback.history.applied(to: item), isChosen: column(on: line, chosen) == index) { page.choose(line, index) }
            .onAppear { page.feed(of: rail).readOn(from: line.offset + index, of: rail, order: page.order(of: rail)) }
    }

    private func tabs(_ line: TVPage.Line, _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        pills(line, page.tabs.map { Text($0.localizedName) }, current: page.tabs.firstIndex { $0.id == page.chosenTab }, chosen)
    }

    private func pills(_ line: TVPage.Line, _ names: [Text], current: Int?, _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        let column = column(on: line, chosen)
        return TVPills(chosen: column, resting: current ?? 0) {
            ForEach(names.indices, id: \.self) { index in
                TVPill(label: names[index], isChosen: column == index, isCurrent: index == current) { page.choose(line, index) }
                    .id(index)
            }
        }
    }

    @ViewBuilder private func message(_ lines: [TVPage.Line], _ chosen: (line: TVPage.Line, column: Int)?) -> some View {
        if let failure = page.failure, let line = lines.first(where: { $0.kind == .failure }) {
            VStack(spacing: 30 * unit) {
                Text(failure).tvFont(32)
                HStack(spacing: 24 * unit) {
                    TVPill(label: Text("Sign In"), isChosen: column(on: line, chosen) == 0) { page.choose(line, 0) }
                    TVPill(label: Text("Try Again"), isChosen: column(on: line, chosen) == 1) { page.choose(line, 1) }
                }
            }
        } else if page.path == nil {
            Text("Find movies and series").tvFont(32).opacity(0.6)
        } else if page.catalogPage == nil {
            ProgressView().controlSize(.large)
        } else if page.isEmpty {
            Text("Nothing Here").tvFont(32).opacity(0.6)
        }
    }

    private func column(on line: TVPage.Line, _ chosen: (line: TVPage.Line, column: Int)?) -> Int? {
        guard isFront, let chosen, chosen.line.focus.id == line.focus.id else { return nil }
        return chosen.column
    }
}

/// Reads the cards of a row, and tells the page what there is to choose from.
private struct TVFeeding: ViewModifier {
    let page: TVPage
    let rail: Rail

    func body(content: Content) -> some View {
        let feed = page.feed(of: rail)
        let order = page.order(of: rail)
        // Nil while they are still loading.
        let items: [CatalogItem]? = feed.isEmpty(rail) ? [] : feed.isLoading(rail, order: order) ? nil : feed.items(of: rail, order: order)
        content
            .onChange(of: items, initial: true) { page.report(items, of: rail) }
            .modifier(RailLoading(rail: rail, feed: feed, season: page.season(of: rail), order: order) {
                page.sortingFailed(in: rail)
            })
    }
}
