/// The lines of cards on a page, as the arrow keys move through them.
public struct ShelfMap: Equatable, Sendable {
    /// One line on screen: the featured title, a choice of season, a rail, or one line of a grid.
    public struct Line: Equatable, Sendable {
        /// Nil for the featured title.
        public var railID: String?
        /// Index in the rail of the line's first card.
        public var offset = 0
        /// Nil while the rail's cards are still loading.
        public var count: Int?
        /// True for the choice of season above the rail's cards.
        public var isSeasons = false
    }

    public enum Target: Equatable, Sendable {
        case featured
        case seasons(railID: String)
        case card(railID: String, index: Int)
    }

    public let lines: [Line]
    public var counts: [Int?] { lines.map(\.count) }

    /// `cardCounts` has no entry for a rail that is still loading. `columns` is the width of a grid,
    /// or nil when every rail is a single row. `withSeasons` names the rails that offer seasons.
    public init(hasFeatured: Bool, railIDs: [String], withSeasons: Set<String> = [], cardCounts: [String: Int],
                columns: Int?) {
        var lines = hasFeatured ? [Line(count: 1)] : []
        for id in railIDs {
            if withSeasons.contains(id) { lines.append(Line(railID: id, count: 1, isSeasons: true)) }
            let count = cardCounts[id]
            if let columns, let count, count > 0 {
                lines += stride(from: 0, to: count, by: columns)
                    .map { Line(railID: id, offset: $0, count: min(columns, count - $0)) }
            } else {
                lines.append(Line(railID: id, count: count))
            }
        }
        self.lines = lines
    }

    /// What the cursor is on, or nil when there is nothing to choose there.
    public func target(at cursor: ShelfCursor) -> Target? {
        guard lines.indices.contains(cursor.row) else { return nil }
        let line = lines[cursor.row]
        guard let railID = line.railID else { return .featured }
        if line.isSeasons { return .seasons(railID: railID) }
        guard let count = line.count, count > 0 else { return nil }
        return .card(railID: railID, index: line.offset + cursor.shownColumn(of: count))
    }
}
