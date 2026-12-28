/// The card chosen with the keyboard, in a page made of rows.
public struct ShelfCursor: Equatable, Sendable {
    public enum Direction: Sendable { case up, down, left, right }

    public var row, column: Int

    public init(row: Int = 0, column: Int = 0) {
        (self.row, self.column) = (row, column)
    }

    /// The column is kept when changing rows, so a short row does not lose the place.
    public func shownColumn(of count: Int) -> Int {
        max(0, min(column, count - 1))
    }

    /// `counts` holds the cards per row; nil marks a row whose cards are still loading.
    public mutating func move(_ direction: Direction, counts: [Int?]) {
        guard counts.indices.contains(row) else { return self = ShelfCursor() }
        let count = counts[row] ?? 0
        switch direction {
        case .left: column = max(shownColumn(of: count) - 1, 0)
        case .right: column = max(0, min(shownColumn(of: count) + 1, count - 1))
        case .up: row = counts[..<row].lastIndex { $0 != 0 } ?? row
        case .down: row = counts[(row + 1)...].firstIndex { $0 != 0 } ?? row
        }
    }
}
