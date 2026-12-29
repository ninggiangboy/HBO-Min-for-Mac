import Foundation
import Testing
@testable import HBOMinCore

/// Answers each call with the next prepared reply for its path. Runs out into nil, like a page
/// that cannot make the call.
@MainActor
private final class StubTransport: ServiceTransport {
    var replies: [String: [ServiceReply?]]
    private(set) var calls: [String] = []

    init(_ replies: [String: [ServiceReply?]]) { self.replies = replies }

    private func next(_ path: String) -> ServiceReply? {
        calls.append(path)
        guard replies[path]?.isEmpty == false else { return nil }
        return replies[path]?.removeFirst()
    }

    func get(_ path: String) async -> ServiceReply? { next(path) }
    func post(_ path: String, body: String) async -> ServiceReply? { next(path) }
    func delete(_ path: String) async -> ServiceReply? { next("DELETE " + path) }
    func requestPlayback(body: String, client: String, device: String) async -> ServiceReply? { next("playback") }
}

private func reply(_ status: Int, _ body: String = "{}") -> ServiceReply {
    ServiceReply(status: status, body: Data(body.utf8))
}

private let emptyPage = #"{"data":{"type":"collection","id":"c"}}"#

@MainActor
private func client(_ transport: StubTransport) -> CatalogClient {
    CatalogClient(transport: transport, retryDelay: .zero)
}

@MainActor
@Test func retriesWhileThePageCannotMakeTheCall() async throws {
    let transport = StubTransport(["/a": [nil, nil, reply(200, emptyPage)]])
    #expect(try await client(transport).page("/a").rails.isEmpty)
    #expect(transport.calls.count == 3)
}

@MainActor
@Test func givesUpAsSignedOutWhenThePageNeverAnswers() async {
    let transport = StubTransport([:])
    await #expect(throws: CatalogError.signedOut) { try await client(transport).page("/a") }
    #expect(transport.calls.count == 15)
}

@MainActor
@Test(arguments: [(0, CatalogError.signedOut), (401, .signedOut), (403, .signedOut), (500, .failed(500))])
func tellsSignedOutFromFailed(status: Int, error: CatalogError) async {
    let transport = StubTransport(["/a": [reply(status)]])
    await #expect(throws: error) { try await client(transport).page("/a") }
}

@MainActor
@Test func readsTheProfileInUse() async {
    let user = #"{"data":{"type":"user","id":"u","attributes":{"selectedProfileId":"p2"}}}"#
    let profiles = #"{"data":[{"id":"p1","attributes":{"profileName":"One"}},{"id":"p2","attributes":{"profileName":"Two"}}]}"#
    let transport = StubTransport(["/users/me": [reply(200, user)], "/users/me/profiles": [reply(200, profiles)]])
    #expect(await client(transport).profile()?.name == "Two")
}

@MainActor
@Test func reportsTheStatusWhenThereIsNoStream() async throws {
    let stream = """
    {"manifest":{"url":"https://c.example/a.m3u8"},
     "drm":{"schemes":{"fairplay":{"certificateUrl":"https://c.example/c","licenseUrl":"https://l.example/k"}}}}
    """
    let playback = PlaybackClient(transport: StubTransport(["playback": [reply(200, stream), reply(403), reply(200), nil]]))
    #expect(try await playback.offer(editID: "e", session: "s").manifest.host() == "c.example")
    for status in [403, 200, nil] {
        await #expect(throws: NoStreamError(status: status)) { try await playback.offer(editID: "e", session: "s") }
    }
}

@MainActor
@Test func passesOnWhatCameOfAReport() async {
    let transport = StubTransport([ProgressReport.path: [reply(200, #"{"nextUpdateSec":30}"#), reply(500), nil]])
    let client = ProgressClient(transport: transport)
    #expect(await client.send("a") == ProgressReply(status: 200, nextInterval: 30))
    #expect(await client.send("b") == ProgressReply(status: 500, nextInterval: nil))
    #expect(await client.send("c") == ProgressReply(status: nil, nextInterval: nil))
}

@Test(arguments: [(#"{"nextUpdateSec":30}"#, 30.0), (#"{"nextUpdateSec":1}"#, 10), (#"{"nextUpdateSec":900}"#, 120),
                  ("{}", nil), ("", nil)] as [(String, Double?)])
func keepsTheReportIntervalWithinReason(body: String, interval: Double?) {
    #expect(ProgressReport.nextInterval(from: Data(body.utf8)) == interval)
}

@MainActor
@Test func addsToAndRemovesFromMyList() async {
    let transport = StubTransport(["/my-list/show/s1": [reply(201), reply(500)], "DELETE /my-list/show/s1": [reply(204), nil]])
    let client = client(transport)
    #expect(await client.setSaved(true, showID: "s1"))
    #expect(await client.setSaved(true, showID: "s1") == false)
    #expect(await client.setSaved(false, showID: "s1"))
    #expect(await client.setSaved(false, showID: "s1") == false)
}

@MainActor
@Test func readsAWholeRowInItsOwnOrder() async throws {
    func answer(_ ids: [String]) -> ServiceReply {
        let refs = ids.map { #"{"type":"collectionItem","id":"\#($0)"}"# }.joined(separator: ",")
        let shows = ids.map {
            #"{"type":"collectionItem","id":"\#($0)","relationships":{"show":{"data":{"type":"show","id":"\#($0)"}}}},"#
                + #"{"type":"show","id":"\#($0)","attributes":{"name":"\#($0)"}}"#
        }.joined(separator: ",")
        return reply(200, #"{"data":{"type":"collection","id":"c","meta":{"itemsTotalPages":3},"#
            + #""relationships":{"items":{"data":[\#(refs)]}}},"included":[\#(shows)]}"#)
    }
    var rail = Rail(id: "c", items: [])
    rail.pageSize = 30
    let paths = (1...3).map { CatalogPath.page($0, of: rail) }
    let transport = StubTransport([paths[0]: [answer(["a", "b"]), answer(["a"])], paths[1]: [answer(["b", "c"]), reply(500)],
                                   paths[2]: [answer(["d"]), answer(["d"])]])
    let row = Rail(id: "c", items: [])
    #expect(try await client(transport).everything(in: row).map(\.title) == ["a", "b", "c", "d"])
    // Part of a list would look complete once sorted.
    await #expect(throws: CatalogError.failed(500)) { try await client(transport).everything(in: row) }
}
