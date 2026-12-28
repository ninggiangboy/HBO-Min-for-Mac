import Foundation
import Testing
@testable import HBOMinCore

private let offer = PlaybackOffer(data: Data("""
{"manifest":{"url":"https://c.example/a.m3u8"},
 "drm":{"schemes":{"fairplay":{"certificateUrl":"https://c.example/c","licenseUrl":"https://l.example/k"}}},
 "videos":[{"type":"main","start":100,"duration":600,"annotations":[{"type":"end-credits","start":680,"end":700}]}]}
""".utf8))!

private let episode = CatalogItem(id: "video:v", kind: .video, title: "T", editID: "e", videoID: "v",
                                  showID: "s", videoType: "episode")

private func report(at time: Double, item: CatalogItem = episode) -> [String: Any]? {
    ProgressReport.body(item: item, offer: offer, time: time, appSession: "a", playbackSession: "p",
                        now: Date(timeIntervalSince1970: 10))
        .flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
}

@Test func reportsSecondsIntoTheProgrammeNotIntoTheStream() throws {
    let body = try #require(report(at: 160.5))
    #expect(body["positionSec"] as? Double == 60.5)
    #expect(body["creditsStartTimeSec"] as? Double == 580)
    #expect(body["mainContentDurationSec"] as? Double == 600)
    #expect(body["runtimeSec"] as? Double == 600)
    #expect(body["programId"] as? String == "v")
    #expect(body["showId"] as? String == "s")
    #expect(body["editId"] as? String == "e")
    #expect(body["videoType"] as? String == "episode")
    #expect(body["playableStatus"] as? String == "VOD")
    #expect(body["creationTimeEpochMs"] as? Int == 10_000)
}

@Test func staysSilentBeforeTheProgrammeAndWithoutIdentifiers() {
    #expect(report(at: 99) == nil)
    var unknown = episode
    unknown.showID = nil
    #expect(report(at: 200, item: unknown) == nil)
}

@Test func neverReportsPastTheEnd() {
    #expect(report(at: 5000)?["positionSec"] as? Double == 600)
}
