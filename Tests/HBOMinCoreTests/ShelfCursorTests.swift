import Testing
@testable import HBOMinCore

@Test func movesAlongARowAndStopsAtItsEnds() {
    var cursor = ShelfCursor()
    cursor.move(.left, counts: [3])
    #expect(cursor == ShelfCursor(row: 0, column: 0))
    for _ in 0..<5 { cursor.move(.right, counts: [3]) }
    #expect(cursor == ShelfCursor(row: 0, column: 2))
}

@Test func remembersTheColumnAcrossShorterRowsAndSkipsEmptyOnes() {
    var cursor = ShelfCursor(row: 0, column: 4)
    // The second row is known to be empty, the third has not loaded yet.
    let counts: [Int?] = [6, 0, nil, 2]
    cursor.move(.down, counts: counts)
    #expect(cursor.row == 2)
    cursor.move(.down, counts: counts)
    #expect(cursor == ShelfCursor(row: 3, column: 4))
    #expect(cursor.shownColumn(of: 2) == 1)
    cursor.move(.left, counts: counts)
    #expect(cursor.column == 0)
    cursor.move(.down, counts: counts)
    #expect(cursor.row == 3)
    cursor.move(.up, counts: counts)
    cursor.move(.up, counts: counts)
    #expect(cursor.row == 0)
}
