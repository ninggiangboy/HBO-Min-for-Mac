import Foundation
import Testing
@testable import HBOMinCore

@Test func asksForHLSAndFairPlayAsAnAppleTV() throws {
    let body = try PlaybackRequest.body(editID: "e1", sessionID: "s")
    let json = try #require(try JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])
    let capabilities = try #require(json["capabilities"] as? [String: Any])
    #expect(json["editId"] as? String == "e1")
    #expect((capabilities["manifests"] as? [String: [String: Any]])?["formats"]?.keys.sorted() == ["hls"])
    #expect((json["deviceInfo"] as? [String: Any])?["platform"] as? String == "TVOS")
}

private func answer(manifest: String, license: String = "https://l.example/k") -> Data {
    Data("""
    {"manifest":{"url":"\(manifest)"},
     "drm":{"schemes":{"fairplay":{"certificateUrl":"https://c.example/c","licenseUrl":"\(license)"}}},
     "videos":[{"type":"bumper","start":0},{"type":"main","start":7.5,"defaultAudioSelection":{"language":"ko-KR"}}]}
    """.utf8)
}

@Test func acceptsOnlyProtectedHLSOverHTTPS() throws {
    let offer = try #require(PlaybackOffer(data: answer(manifest: "https://c.example/a.m3u8?auth=x")))
    #expect(offer.programmeStart == 7.5)
    #expect(offer.audioLanguage == "ko-KR")
    #expect(PlaybackOffer(data: answer(manifest: "https://c.example/dash.mpd")) == nil)
    #expect(PlaybackOffer(data: answer(manifest: "https://c.example/a.m3u8", license: "http://l.example/k")) == nil)
    #expect(PlaybackOffer(data: Data("{}".utf8)) == nil)
}
