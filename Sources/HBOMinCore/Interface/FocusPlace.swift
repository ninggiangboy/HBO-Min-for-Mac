/// One line of things to choose from in TV mode: buttons, a row of cards, or one line of a grid.
public struct FocusLine: Equatable, Sendable {
    public var id: String
    /// Nil while what is on the line is still loading.
    public var count: Int?
    /// Lines of the same grid share a name here, and so keep the column between them.
    public var grid: String?

    public init(id: String, count: Int?, grid: String? = nil) {
        (self.id, self.count, self.grid) = (id, count, grid)
    }
}

/// What is chosen on a screen in TV mode. Lines are known by name rather than by number, so one that
/// loads or goes away elsewhere does not move the viewer, and each remembers its own place.
public struct FocusPlace: Equatable, Sendable {
    public enum Direction: Sendable { case up, down, left, right }

    private var line: String?
    /// Where the line was, for when it is gone.
    private var lastRow = 0
    private var columns: [String: Int] = [:]

    public init() {}

    /// The number of the chosen line, or nil when there is nothing to choose.
    public func row(in lines: [FocusLine]) -> Int? {
        if let row = lines.firstIndex(where: { $0.id == line && $0.count != 0 }) { return row }
        let start = min(lastRow, lines.count)
        return lines[start...].firstIndex { $0.count != 0 } ?? lines[..<start].lastIndex { $0.count != 0 }
    }

    /// The number of the chosen thing on a line.
    public func column(in line: FocusLine) -> Int {
        max(0, min(columns[line.grid ?? line.id] ?? 0, (line.count ?? 1) - 1))
    }

    public mutating func choose(_ line: FocusLine, column: Int, in lines: [FocusLine]) {
        (self.line, lastRow) = (line.id, lines.firstIndex(of: line) ?? lastRow)
        columns[line.grid ?? line.id] = column
    }

    /// Starts a line, or the grid of this name, from its beginning again, when it is about to hold
    /// something else.
    public mutating func forget(_ name: String) { columns[name] = nil }

    /// Moves one step. False when there is nothing further that way.
    public mutating func move(_ direction: Direction, in lines: [FocusLine]) -> Bool {
        guard let row = row(in: lines) else { return false }
        let line = lines[row]
        let column = column(in: line)
        switch direction {
        case .left, .right:
            let next = column + (direction == .left ? -1 : 1)
            guard next >= 0, next < line.count ?? 0 else { return false }
            choose(line, column: next, in: lines)
        case .up, .down:
            let next = direction == .up ? lines[..<row].lastIndex { $0.count != 0 }
                : lines[(row + 1)...].firstIndex { $0.count != 0 }
            guard let next else { return false }
            // Into the same column of a grid, but back to where another line was left.
            choose(lines[next], column: self.column(in: lines[next]), in: lines)
        }
        return true
    }
}
