import Testing
@testable import HBOMinCore

/// Holds the place, since an expectation cannot change a value it looks at.
private final class Viewer {
    private var place = FocusPlace()

    func move(_ direction: FocusPlace.Direction, in lines: [FocusLine]) -> Bool { place.move(direction, in: lines) }

    func forget(_ name: String) { place.forget(name) }

    func chosen(in lines: [FocusLine]) -> String? {
        place.row(in: lines).map { "\(lines[$0].id)\(place.column(in: lines[$0]))" }
    }
}

@Test func eachLineRemembersItsOwnPlace() {
    let lines = [FocusLine(id: "a", count: 5), FocusLine(id: "b", count: 5)]
    let place = Viewer()
    #expect(place.chosen(in: lines) == "a0")
    for _ in 0..<3 { #expect(place.move(.right, in: lines)) }
    #expect(place.move(.down, in: lines))
    #expect(place.chosen(in: lines) == "b0")
    #expect(place.move(.right, in: lines))
    #expect(place.move(.up, in: lines))
    #expect(place.chosen(in: lines) == "a3")
    #expect(place.move(.down, in: lines))
    #expect(place.chosen(in: lines) == "b1")
}

@Test func aGridKeepsTheColumn() {
    let lines = [FocusLine(id: "a", count: 4, grid: "g"), FocusLine(id: "b", count: 4, grid: "g"),
                 FocusLine(id: "c", count: 2, grid: "g")]
    let place = Viewer()
    for _ in 0..<3 { _ = place.move(.right, in: lines) }
    #expect(place.move(.down, in: lines))
    #expect(place.chosen(in: lines) == "b3")
    #expect(place.move(.down, in: lines))
    #expect(place.chosen(in: lines) == "c1")
}

@Test func tellsWhenThereIsNothingFurther() {
    let lines = [FocusLine(id: "a", count: 2), FocusLine(id: "empty", count: 0), FocusLine(id: "loading", count: nil)]
    let place = Viewer()
    #expect(!place.move(.left, in: lines))
    #expect(!place.move(.up, in: lines))
    #expect(place.move(.down, in: lines))
    #expect(place.chosen(in: lines) == "loading0")
    #expect(!place.move(.right, in: lines))
    #expect(!place.move(.down, in: lines))
    #expect(!place.move(.down, in: []))
    #expect(place.chosen(in: []) == nil)
}

@Test func staysOnItsLineWhileOthersComeAndGo() {
    var lines = [FocusLine(id: "a", count: 2), FocusLine(id: "b", count: 2), FocusLine(id: "c", count: 2)]
    let place = Viewer()
    _ = place.move(.down, in: lines)
    lines.insert(FocusLine(id: "new", count: 3), at: 0)
    #expect(place.chosen(in: lines) == "b0")
    // Its own line going away leaves the one that took its place.
    #expect(place.chosen(in: [FocusLine(id: "a", count: 2), FocusLine(id: "c", count: 2)]) == "c0")
    #expect(place.chosen(in: [FocusLine(id: "a", count: 2)]) == "a0")
}

@Test func startsALineAgainWhenItHoldsSomethingElse() {
    let lines = [FocusLine(id: "a", count: 4), FocusLine(id: "b", count: 4, grid: "g")]
    let place = Viewer()
    #expect(place.move(.right, in: lines))
    #expect(place.move(.down, in: lines))
    #expect(place.move(.right, in: lines))
    place.forget("a")
    #expect(place.chosen(in: lines) == "b1")
    place.forget("g")
    #expect(place.chosen(in: lines) == "b0")
    #expect(place.move(.up, in: lines))
    #expect(place.chosen(in: lines) == "a0")
}
