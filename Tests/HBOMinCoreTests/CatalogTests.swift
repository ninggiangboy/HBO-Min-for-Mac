import Foundation
import Testing
@testable import HBOMinCore

private func resource(_ type: String, _ id: String, _ attributes: [String: Any] = [:],
                      _ relationships: [String: [(String, String)]] = [:]) -> [String: Any] {
    ["type": type, "id": id, "attributes": attributes, "relationships": relationships.reduce(into: [String: Any]()) { result, pair in
        let refs = pair.value.map { ["type": $0.0, "id": $0.1] }
        // The service sends a show or an edit as one reference, not as a list.
        result[pair.key] = ["data": ["show", "edit"].contains(pair.key) ? refs[0] as Any : refs]
    }]
}

private func response(_ root: [String: Any], _ included: [[String: Any]]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["data": root, "included": included])
}

@Test func readsHeroEpisodesAndSeasons() throws {
    var root = resource("route", "r0")
    root["relationships"] = ["target": ["data": ["type": "page", "id": "p"]]]
    let component: [String: Any] = ["mandatoryParams": "pf[show.id]=s1", "filters": [[
        "id": "seasonNumber", "initiallySelectedOptionIds": ["2"],
        "options": [["id": "1", "value": "1", "parameter": "pf[seasonNumber]=1"],
                    ["id": "2", "value": "2", "parameter": "pf[seasonNumber]=2"]],
    ]]]
    let data = try response(root, [
        resource("page", "p", ["title": "Page"], ["items": [("pageItem", "h"), ("pageItem", "e")]]),
        resource("pageItem", "h", [:], ["collection": [("collection", "hero")]]),
        resource("pageItem", "e", [:], ["collection": [("collection", "eps")]]),
        resource("collection", "hero", ["alias": "sample-page-rail-hero"], ["items": [("collectionItem", "a")]]),
        resource("collectionItem", "a", [:], ["show": [("show", "s1")]]),
        resource("collection", "eps", ["title": "Episodes", "component": component],
                 ["items": [("collectionItem", "b")]]),
        resource("collectionItem", "b", [:], ["video": [("video", "v1")]]),
        resource("show", "s1", ["name": "Sample Series", "showType": "SERIES", "isFavorite": true],
                 ["images": [("image", "i")], "routes": [("route", "rs")]]),
        resource("route", "rs", ["url": "/show/s1"]),
        resource("image", "i", ["kind": "default", "src": "https://img.example/a"]),
        resource("video", "v1", ["name": "Sample Episode", "videoType": "EPISODE", "seasonNumber": 2,
                                 "episodeNumber": 3, "viewingHistory": ["position": 30_000, "completed": false]],
                 ["show": [("show", "s1")], "edit": [("edit", "ed")]]),
        resource("edit", "ed", ["duration": 120000], ["routes": [("route", "rw")]]),
        resource("route", "rw", ["url": "/video/watch/v1/ed"]),
    ])

    let page = try #require(Catalog.page(from: data))
    #expect(page.hero?.title == "Sample Series")
    #expect(page.hero?.kind == .series)
    #expect(page.hero?.route == "/show/s1")
    #expect(page.hero?.showID == "s1")
    #expect(page.hero?.isSaved == true)
    #expect(page.rails.count == 1)
    let episode = try #require(page.rails.first?.items.first)
    #expect(episode.watch == "/video/watch/v1/ed")
    #expect(episode.subtitle == "Season 2, episode 3 · Sample Series")
    #expect(episode.progress == 0.25)
    #expect(episode.editID == "ed")
    #expect(episode.position == 30)
    #expect(episode.videoID == "v1")
    #expect(episode.showID == "s1")
    #expect(episode.videoType == "episode")
    #expect(episode.landscape?.host() == "img.example")

    let picker = try #require(page.rails.first?.seasons)
    #expect(picker.selected == "2")
    #expect(CatalogPath.season(picker, option: picker.options[0])
        .hasSuffix("&pf%5Bshow.id%5D=s1&pf%5BseasonNumber%5D=1"))
}

@Test func flattensNestedCollectionsAndSkipsHiddenItems() throws {
    let data = try response(
        resource("collection", "tabs", [:], ["items": [("collectionItem", "t")]]), [
            resource("collectionItem", "t", [:], ["collection": [("collection", "inner")]]),
            resource("collection", "inner", ["title": "Inner"],
                     ["items": [("collectionItem", "a"), ("collectionItem", "b")]]),
            resource("collectionItem", "a", [:], ["show": [("show", "m")]]),
            resource("collectionItem", "b", ["hidden": true], ["show": [("show", "n")]]),
            resource("show", "m", ["name": "Sample Movie", "showType": "MOVIE"]),
            resource("show", "n", ["name": "Hidden"]),
        ])
    let page = try #require(Catalog.page(from: data))
    #expect(page.rails.map(\.title) == ["Inner"])
    #expect(page.rails.first?.items.map(\.kind) == [.movie])
}

@Test func marksEmptyRowsForLaterLoading() throws {
    var root = resource("route", "r0")
    root["relationships"] = ["target": ["data": ["type": "page", "id": "p"]]]
    let data = try response(root, [
        resource("page", "p", [:], ["items": [("pageItem", "i")]]),
        resource("pageItem", "i", [:], ["collection": [("collection", "later")]]),
        resource("collection", "later", ["component": ["mandatoryParams": "pf[x.id]=1"]]),
    ])
    let rail = try #require(Catalog.page(from: data)?.rails.first)
    #expect(rail.items.isEmpty)
    #expect(rail.deferred?.hasPrefix("/cms/collections/later?") == true)
    #expect(rail.deferred?.hasSuffix("&pf%5Bx.id%5D=1") == true)
}

@Test(arguments: [(300, "300"), (520, "600"), (840, "1080"), (4000, "1280")])
func asksForAnImageWidthTheServerAccepts(pixels: Int, width: String) throws {
    let url = ArtworkURL.sized(try #require(URL(string: "https://img.example/a")), pixels: pixels)
    #expect(url.query() == "w=\(width)")
}

@Test func encodesSearchText() {
    #expect(CatalogPath.search("a&b c").hasSuffix("contentFilter%5Bquery%5D=a%26b%20c"))
    #expect(Catalog.page(from: Data("not json".utf8)) == nil)
}

@Test func readsTheVideosThatFollow() throws {
    let data = try JSONSerialization.data(withJSONObject: [
        "data": [resource("video", "v2", ["name": "Next", "videoType": "EPISODE", "seasonNumber": 1,
                                          "episodeNumber": 2], ["edit": [("edit", "e2")]]),
                 resource("video", "v3", ["name": "Later"], ["edit": [("edit", "e3")]])],
        "included": [resource("edit", "e2"), resource("edit", "e3")],
    ])
    let videos = Catalog.videos(from: data)
    #expect(videos.map(\.videoID) == ["v2", "v3"])
    #expect(videos.first?.editID == "e2")
    #expect(Catalog.videos(from: Data("{}".utf8)).isEmpty)
}

@Test func marksTheShowcaseRow() throws {
    let data = try response(
        resource("collection", "tabs", [:], ["items": [("collectionItem", "t"), ("collectionItem", "u")]]), [
            resource("collectionItem", "t", [:], ["collection": [("collection", "top")]]),
            resource("collectionItem", "u", [:], ["collection": [("collection", "row")]]),
            resource("collection", "top", ["alias": "home-hero-carousel", "title": "internal"],
                     ["items": [("collectionItem", "a")]]),
            resource("collection", "row", ["alias": "picks", "title": "Picks"], ["items": [("collectionItem", "a")]]),
            resource("collectionItem", "a", [:], ["show": [("show", "m")]]),
            resource("show", "m", ["name": "Film", "showType": "MOVIE"]),
        ])
    let rails = try #require(Catalog.page(from: data)).rails
    #expect(rails.map(\.featured) == [true, false])
    #expect(rails.first?.title == nil)
}

@Test func namesTheSelectedProfile() throws {
    let user = try response(resource("user", "u", ["selectedProfileId": "p2"]), [])
    let profiles = try JSONSerialization.data(withJSONObject: ["data": [
        resource("profile", "p1", ["profileName": "An"]), resource("profile", "p2", ["profileName": "Bình"]),
    ]])
    #expect(Catalog.profile(user: user, profiles: profiles) == Profile(id: "p2", name: "Bình"))

    let unknown = try response(resource("user", "u", ["selectedProfileId": "gone"]), [])
    #expect(Catalog.profile(user: unknown, profiles: profiles) == nil)
}

@Test func readsTabsAndListsOfEverything() throws {
    func list(_ id: String, _ alias: String) -> [String: Any] {
        resource("collection", id, ["alias": alias, "title": "A-Z", "component": ["customAttributes": ["grid": true]]],
                 ["items": [("collectionItem", "a")]])
    }
    let tab: [String: Any] = ["id": "tab"]
    let data = try response(
        resource("collection", "tabs", ["component": ["id": "tab-group"]],
                 ["items": [("collectionItem", "t"), ("collectionItem", "u")]]), [
            resource("collectionItem", "t", [:], ["collection": [("collection", "t1")]]),
            resource("collectionItem", "u", [:], ["collection": [("collection", "t2")]]),
            resource("collection", "t1", ["title": "A-Z", "component": tab], ["items": [("collectionItem", "l1")]]),
            resource("collection", "t2", ["title": "Movies", "component": tab], ["items": [("collectionItem", "l2")]]),
            resource("collectionItem", "l1", [:], ["collection": [("collection", "all")]]),
            resource("collectionItem", "l2", [:], ["collection": [("collection", "picks")]]),
            list("all", "genre-drama-page-a-z-rail"), list("picks", "for-you-grid"),
            resource("collectionItem", "a", [:], ["show": [("show", "m")]]),
            resource("show", "m", ["name": "Film", "showType": "MOVIE", "premiereDate": "2008-08-14T00:01:00Z",
                                   "firstAvailableDate": "2026-04-22T17:00:00Z"]),
        ])
    let page = try #require(Catalog.page(from: data))
    #expect(page.tabs == [.init(id: "t1", title: "A-Z"), .init(id: "t2", title: "Movies")])
    #expect(page.rails.map(\.tab) == ["t1", "t2"])
    #expect(page.rails.map(\.isAlphabetical) == [true, false])
    let film = try #require(page.rails.first?.items.first)
    #expect(film.released == Date(timeIntervalSince1970: 1_218_672_060))
    #expect(film.added == Date(timeIntervalSince1970: 1_776_877_200))
}

@Test(arguments: [("hub-page-a-z-rail", "&pf%5Bx.id%5D=1"), ("hub-page-rail-for-you", "&pf%5Bwpo.page%5D=p&pf%5Bx.id%5D=1")])
func asksForTheWholeListRatherThanPicksFromIt(alias: String, query: String) throws {
    var root = resource("route", "r0")
    root["relationships"] = ["target": ["data": ["type": "page", "id": "p"]]]
    let component: [String: Any] = ["mandatoryParams": "pf[wpo.page]=p&pf[x.id]=1", "customAttributes": ["grid": true]]
    let data = try response(root, [
        resource("page", "p", [:], ["items": [("pageItem", "i")]]),
        resource("pageItem", "i", [:], ["collection": [("collection", "list")]]),
        resource("collection", "list", ["alias": alias, "component": component]),
    ])
    let rail = try #require(Catalog.page(from: data)?.rails.first)
    #expect(rail.deferred == CatalogPath.collection("list") + query)
    #expect(CatalogPath.page(2, of: rail).contains(query + "&page"))
}
