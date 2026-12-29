/// The lines of cards on a page, as the arrow keys move through them.
public struct ShelfMap: Equatable, Sendable {
    /// Something above cards that the left and right arrows change.
    public enum Control: Sendable { case tabs, seasons, order }

    /// One line on screen: the featured title, a control, a rail, or one line of a grid.
    public struct Line: Equatable, Sendable {
        /// Nil for the featured title and the tabs.
        public var railID: String?
        /// Index in the rail of the line's first card.
        public var offset = 0
        /// Nil while the rail's cards are still loading.
        public var count: Int?
        public var control: Control?
    }

    public enum Target: Equatable, Sendable {
        case featured
        case tabs
        case seasons(railID: String)
        case order(railID: String)
        case card(railID: String, index: Int)
    }

    public let lines: [Line]
    public var counts: [Int?] { lines.map(\.count) }

    /// `cardCounts` has no entry for a rail that is still loading. `columns` holds the width of each
    /// rail that is a grid. `withSeasons` and `withOrder` name the rails that offer seasons or sorting.
    public init(hasFeatured: Bool, hasTabs: Bool = false, railIDs: [String], withSeasons: Set<String> = [],
                withOrder: Set<String> = [], cardCounts: [String: Int], columns: [String: Int] = [:]) {
        var lines = hasFeatured ? [Line(count: 1)] : []
        if hasTabs { lines.append(Line(count: 1, control: .tabs)) }
        for id in railIDs {
            if withSeasons.contains(id) { lines.append(Line(railID: id, count: 1, control: .seasons)) }
            let count = cardCounts[id]
            // An empty rail is not shown at all.
            if withOrder.contains(id), count != 0 { lines.append(Line(railID: id, count: 1, control: .order)) }
            if let columns = columns[id], let count, count > 0 {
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
        guard let railID = line.railID else { return line.control == .tabs ? .tabs : .featured }
        switch line.control {
        case .seasons: return .seasons(railID: railID)
        case .order: return .order(railID: railID)
        case .tabs, nil: break
        }
        guard let count = line.count, count > 0 else { return nil }
        return .card(railID: railID, index: line.offset + cursor.shownColumn(of: count))
    }
}
