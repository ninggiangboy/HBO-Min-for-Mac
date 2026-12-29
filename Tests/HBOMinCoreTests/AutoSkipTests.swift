import Testing
@testable import HBOMinCore

@Test func skipsEachPartOnceSoGoingBackShowsIt() {
    var skipping = AutoSkip()
    #expect(skipping.target(for: nil) == nil)
    #expect(skipping.target(for: .skip(.recap, to: 60)) == 60)
    #expect(skipping.target(for: .skip(.intro, to: 120)) == 120)
    #expect(skipping.target(for: .skip(.intro, to: 120)) == nil)
}

@Test func leavesOtherPromptsToTheViewer() {
    var skipping = AutoSkip()
    #expect(skipping.target(for: .upNext) == nil)
    #expect(skipping.target(for: .enterProgramme(to: 10)) == nil)
}
