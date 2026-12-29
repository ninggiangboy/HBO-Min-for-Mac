import Testing
@testable import HBOMinCore

private let options = [TrackOption(name: "Vietnamese", language: "vi"),
                       TrackOption(name: "English CC", language: "en", isDescriptive: true),
                       TrackOption(name: "English (UK)", language: "en-GB"),
                       TrackOption(name: "Spanish (Latin America)", language: "es-419")]

@Test func prefersTheTrackWithTheSameName() {
    #expect(TrackChoice.index(in: options, name: "English CC", languages: ["vi"]) == 1)
}

@Test func staysInTheChosenLanguageWhenTheNameDiffers() {
    let named = [options[0], options[1]]
    #expect(TrackChoice.index(in: named, name: "English", languages: ["en", "vi"]) == 1)
    #expect(TrackChoice.index(in: options, name: "Spanish", languages: ["es-ES", "vi"]) == 3)
}

@Test func prefersTheSameRegionAndThenPlainTracks() {
    #expect(TrackChoice.index(in: options, name: nil, languages: ["en-GB"]) == 2)
    let both = [TrackOption(name: "English CC", language: "en", isDescriptive: true), TrackOption(name: "English", language: "en")]
    #expect(TrackChoice.index(in: both, name: nil, languages: ["en"]) == 1)
}

@Test func movesOnToTheNextLanguageOrChoosesNone() {
    #expect(TrackChoice.index(in: options, name: "Thai", languages: ["th", "vi"]) == 0)
    #expect(TrackChoice.index(in: options, name: "Thai", languages: ["th"]) == nil)
    #expect(TrackChoice.index(in: [TrackOption(name: "?", language: nil)], name: nil, languages: ["en"]) == nil)
}
