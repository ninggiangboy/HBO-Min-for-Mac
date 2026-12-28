import Foundation
import Testing
@testable import HBOMinCore

@Test func triesABrokenStreamAgainThreeTimesThenGivesUp() {
    var recovery = PlaybackRecovery()
    #expect(recovery.delay(afterBreakAt: 500, hadPlayed: true) == .seconds(1))
    // The next attempts break before they play.
    #expect(recovery.delay(afterBreakAt: 500, hadPlayed: false) == .seconds(4))
    #expect(recovery.delay(afterBreakAt: 505, hadPlayed: true) == .seconds(10))
    #expect(recovery.delay(afterBreakAt: 505, hadPlayed: false) == nil)
}

@Test func startsCountingAgainAfterAMinuteOfPlayback() {
    var recovery = PlaybackRecovery()
    for _ in 0..<3 { _ = recovery.delay(afterBreakAt: 500, hadPlayed: true) }
    #expect(recovery.delay(afterBreakAt: 561, hadPlayed: true) == .seconds(1))
}

@Test func doesNotRepeatAStreamThatNeverPlayed() {
    var recovery = PlaybackRecovery()
    #expect(recovery.delay(afterBreakAt: 0, hadPlayed: false) == nil)
}

@Test(arguments: [(#","expirationDate":"2026-12-28T10:00:00Z""#, 1_798_452_000.0),
                  (#","expirationDate":"2026-12-28T10:00:00.500Z""#, 1_798_452_000.5),
                  (#","expirationDate":"soon""#, nil), ("", nil)] as [(String, Double?)])
func readsWhenTheKeysExpire(field: String, seconds: Double?) throws {
    let offer = try #require(PlaybackOffer(data: Data("""
    {"manifest":{"url":"https://c.example/a.m3u8"},"drm":{"schemes":{"fairplay":
     {"certificateUrl":"https://c.example/c","licenseUrl":"https://l.example/k"}}\(field)}}
    """.utf8)))
    #expect(offer.keysExpire?.timeIntervalSince1970 == seconds)
}
