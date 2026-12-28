import Foundation
import Testing
@testable import HBOMinCore

private let offer = PlaybackOffer(data: Data("""
{"manifest":{"url":"https://c.example/a.m3u8"},
 "drm":{"schemes":{"fairplay":{"certificateUrl":"https://c.example/c","licenseUrl":"https://l.example/k"}}},
 "videos":[{"type":"main","start":100,"duration":1000,"annotations":[
   {"type":"skip","secondaryType":"intro","start":110,"end":130},
   {"type":"skip","secondaryType":"recap","start":140,"end":160},
   {"type":"end-credits","secondaryType":"","start":1000,"end":1090},
   {"type":"skip","secondaryType":"end-credits","start":1000,"end":1090},
   {"type":"skip","secondaryType":"intro","start":500}
 ]}]}
""".utf8))!

@Test func readsSkipMarkersAndIgnoresIncompleteOnes() {
    #expect(offer.markers.map(\.kind) == [.intro, .recap, .credits])
}

@Test func promptsFollowTheStreamClock() {
    #expect(offer.prompt(at: 0) == .enterProgramme(to: 100))
    #expect(offer.prompt(at: 99.5) == nil)
    #expect(offer.prompt(at: 110) == .skip(.intro, to: 130))
    #expect(offer.prompt(at: 129.5) == nil)
    #expect(offer.prompt(at: 150) == .skip(.recap, to: 160))
    #expect(offer.prompt(at: 999) == nil)
    #expect(offer.prompt(at: 1000) == .upNext)
}

@Test func withoutACreditsMarkerTheProgrammeEndStartsUpNext() throws {
    var plain = offer
    plain.markers = []
    #expect(plain.prompt(at: 1099) == nil)
    #expect(plain.prompt(at: 1100) == .upNext)
    plain.programmeDuration = nil
    #expect(plain.prompt(at: 5000) == nil)
}
