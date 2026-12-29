import Foundation
import Testing
@testable import HBOMinCore

/// Answers by path, and counts what was asked for.
@MainActor
private final class StubTransport: ServiceTransport {
    let replies: [String: Data]
    private(set) var calls: [String] = []

    init(_ replies: [String: Data]) { self.replies = replies }

    func get(_ path: String) async -> ServiceReply? {
        calls.append(path)
        return replies[path].map { ServiceReply(status: 200, body: $0) } ?? ServiceReply(status: 500, body: Data())
    }
    func post(_ path: String, body: String) async -> ServiceReply? { nil }
    func delete(_ path: String) async -> ServiceReply? { nil }
    func requestPlayback(body: String, client: String, device: String) async -> ServiceReply? { nil }
}

private typealias JSON = [String: Any]

private func link(_ type: String, _ id: String) -> JSON { ["data": ["type": type, "id": id]] }

/// A row of episodes of one season, and everything it refers to.
private func row(season: Int, episodes: ClosedRange<Int>, component: JSON = [:], pages: Int = 1) -> [JSON] {
    let ids = episodes.map { "s\(season)e\($0)" }
    let collection: JSON = [
        "type": "collection", "id": "eps", "attributes": ["component": component], "meta": ["itemsTotalPages": pages],
        "relationships": ["items": ["data": ids.map { ["type": "collectionItem", "id": $0] }]],
    ]
    return [collection] + zip(ids, episodes).flatMap { id, number -> [JSON] in
        [["type": "collectionItem", "id": id, "relationships": ["video": link("video", id)]],
         ["type": "video", "id": id,
          "attributes": ["name": id, "videoType": "EPISODE", "seasonNumber": season, "episodeNumber": number],
          "relationships": ["edit": link("edit", "edit-" + id)]],
         ["type": "edit", "id": "edit-" + id]]
    }
}

private func collection(_ row: [JSON]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["data": row[0], "included": Array(row.dropFirst())])
}

private func seriesPage(_ row: [JSON]) throws -> Data {
    let included: [JSON] = [
        ["type": "page", "id": "p", "relationships": ["items": ["data": [["type": "pageItem", "id": "i"]]]]],
        ["type": "pageItem", "id": "i", "relationships": ["collection": link("collection", "eps")]],
    ]
    let root: JSON = ["type": "route", "id": "r", "relationships": ["target": link("page", "p")]]
    return try JSONSerialization.data(withJSONObject: ["data": root, "included": included + row])
}

private var twoSeasons: JSON { ["mandatoryParams": "pf[show.id]=s", "filters": [[
    "id": "seasonNumber", "initiallySelectedOptionIds": ["a"],
    "options": [["id": "a", "value": "1", "parameter": "pf[seasonNumber]=1"],
                ["id": "b", "value": "2", "parameter": "pf[seasonNumber]=2"]],
] as JSON]] }

private func seasonPath(_ number: Int, page: Int = 1) -> String {
    CatalogPath.collection("eps", "pf[show.id]=s", "pf[seasonNumber]=\(number)",
                           page > 1 ? "page[items.number]=\(page)" : "")
}

private func playing(season: Int?, video: String) -> CatalogItem {
    CatalogItem(id: "video:" + video, kind: .video, title: video, route: "/show/s", videoID: video, seasonNumber: season)
}

@MainActor
@Test func findsTheSeasonThatIsPlayingRatherThanTheOneShownFirst() async throws {
    let transport = StubTransport([
        CatalogPath.route("/show/s"): try seriesPage(row(season: 1, episodes: 1...2, component: twoSeasons)),
        seasonPath(2): try collection(row(season: 2, episodes: 1...3)),
    ])
    let list = try await CatalogClient(transport: transport).episodes(around: playing(season: 2, video: "s2e3"))
    #expect(list.season == "b")
    #expect(list.seasons?.options.map(\.number) == [1, 2])
    #expect(list.items.map(\.videoID) == ["s2e1", "s2e2", "s2e3"])
    #expect(list.items.map(\.episodeNumber) == [1, 2, 3])
}

@MainActor
@Test func readsEveryPageOfALongSeason() async throws {
    let transport = StubTransport([
        CatalogPath.route("/show/s"): try seriesPage(row(season: 1, episodes: 1...2, component: twoSeasons)),
        seasonPath(1): try collection(row(season: 1, episodes: 1...2, pages: 3)),
        // The second answer repeats an episode of the first. The third fails.
        seasonPath(1, page: 2): try collection(row(season: 1, episodes: 2...4, pages: 3)),
    ])
    let list = try await CatalogClient(transport: transport).episodes(around: playing(season: 1, video: "s1e1"))
    #expect(list.items.map(\.episodeNumber) == [1, 2, 3, 4])
    #expect(transport.calls.last == seasonPath(1, page: 3))
}

@MainActor
@Test func findsTheEpisodesOfASeriesWithoutAChoiceOfSeason() async throws {
    let transport = StubTransport([CatalogPath.route("/show/s"): try seriesPage(row(season: 1, episodes: 1...2))])
    let list = try await CatalogClient(transport: transport).episodes(around: playing(season: 1, video: "s1e2"))
    #expect(list.seasons == nil)
    #expect(list.items.map(\.videoID) == ["s1e1", "s1e2"])
}

@MainActor
@Test func tellsAFailureFromASeriesWithoutEpisodes() async throws {
    let client = CatalogClient(transport: StubTransport([:]))
    await #expect(throws: CatalogError.failed(500)) {
        try await client.episodes(around: playing(season: 1, video: "s1e1"))
    }
    let unnamed = CatalogItem(id: "video:x", kind: .video, title: "x")
    #expect(try await client.episodes(around: unnamed).items.isEmpty)
}

@Test func leavesOutEpisodesThatCannotBePlayed() {
    let ready = CatalogItem(id: "1", kind: .video, title: "Ready", editID: "e")
    let coming = CatalogItem(id: "2", kind: .video, title: "Coming")
    #expect(EpisodeList(items: [ready, coming]).items == [ready])
}

@Test func fallsBackToTheSeasonShownFirst() {
    let options = (1...3).map { (number: Int) in
        SeasonPicker.Option(id: String(number), label: "", parameter: "", number: number)
    }
    let picker = SeasonPicker(collectionID: "c", mandatory: "", selected: "2", options: options)
    #expect(picker.option(numbered: 3)?.id == "3")
    #expect(picker.option(numbered: 9)?.id == "2")
    #expect(picker.option(numbered: nil)?.id == "2")
}

@MainActor
@Test func readsTheNextAnswerOfALongRow() async throws {
    var long = row(season: 1, episodes: 1...2, component: ["mandatoryParams": "pf[x.id]=1"], pages: 2)
    long[0]["meta"] = ["itemsTotalPages": 2, "itemsPageSize": 20]
    let search = CatalogPath.search("a b")
    let next = CatalogPath.collection("eps", "pf[x.id]=1", "contentFilter%5Bquery%5D=a%20b",
                                      "page[items.number]=2", "page[items.size]=20")
    let client = CatalogClient(transport: StubTransport([
        search: try seriesPage(long),
        next: try collection(row(season: 1, episodes: 3...4)),
    ]))
    let rail = try #require(try await client.page(search).rails.first)
    #expect(rail.pageCount == 2)
    #expect(try await client.items(of: rail, page: 2).map(\.videoID) == ["s1e3", "s1e4"])
    await #expect(throws: CatalogError.failed(500)) { try await client.items(of: rail, page: 3) }
}
