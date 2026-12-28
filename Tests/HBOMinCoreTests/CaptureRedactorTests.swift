import Foundation
import Testing
@testable import HBOMinCore

private func encoded(_ record: CaptureRecord) throws -> String {
    String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
}

@Test func keepsStructureAndDropsEveryValue() throws {
    let record = try #require(CaptureRedactor.record(from: [
        "method": "post",
        "url": "https://api.example.hbomax.com/users/8f14e45f-ceea-467a-9575-0b2c1d3e4f50/items?token=SECRETQ&page=2",
        "status": 200,
        "requestHeaders": ["Authorization", "Content-Type"],
        "requestType": "application/json",
        "requestBody": #"{"email":"someone@example.com","password":"hunter2","remember":true}"#,
        "responseType": "application/json",
        "responseBody": #"{"data":[{"type":"video","title":"Secret Title","n":3},{"extra":null}],"by@mail.com":1}"#,
    ]))
    let text = try encoded(record)
    for secret in ["SECRETQ", "hunter2", "someone@", "Secret Title", "8f14e45f", "by@mail"] {
        #expect(!text.contains(secret), "leaked \(secret)")
    }
    #expect(record.method == "POST")
    #expect(record.path == "/users/<id>/items")
    #expect(record.queryKeys == ["page", "token"])
    #expect(record.requestShape == .object(["email": .leaf("string"), "password": .leaf("string"), "remember": .leaf("bool")]))
    #expect(record.responseShape == .object([
        "data": .array([.object(["type": .leaf("string=video"), "title": .leaf("string"),
                                 "n": .leaf("number"), "extra": .leaf("null")])]),
        "<id>": .leaf("number"),
    ]))
}

@Test func formAndOpaqueBodiesKeepNoValues() {
    #expect(CaptureRedactor.bodyShape("username=a&password=hunter2", contentType: "application/x-www-form-urlencoded")
            == .object(["username": .leaf("string"), "password": .leaf("string")]))
    #expect(CaptureRedactor.bodyShape("hunter2", contentType: "text/plain") == .leaf("<7 bytes>"))
}

@Test func rejectsMessagesWithoutAHost() {
    #expect(CaptureRedactor.record(from: ["method": "GET", "url": "data:text/plain,x"]) == nil)
}

@Test func matchesOnlyStreamingHosts() {
    #expect(Site.isStreamingHost("play.hbomax.com"))
    #expect(Site.isStreamingHost("max.com"))
    #expect(!Site.isStreamingHost("evilhbomax.com"))
    #expect(!Site.isStreamingHost("hbomax.com.example.org"))
}

@Test func parsesPlaybackStats() {
    #expect(PlaybackStats("1280 720 3 4000")?.height == 720)
    #expect(PlaybackStats("") == nil)
}
