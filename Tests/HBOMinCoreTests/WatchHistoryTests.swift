import Foundation
import Testing
@testable import HBOMinCore

private func film(position: Double? = nil, progress: Double? = nil, edit: String = "e") -> CatalogItem {
    CatalogItem(id: "video:v", kind: .video, title: "T", progress: progress, editID: edit, position: position)
}

private func offer(credits: Bool = true) -> PlaybackOffer {
    let marker = credits ? #"{"type":"end-credits","start":680,"end":700}"# : ""
    return PlaybackOffer(data: Data("""
    {"manifest":{"url":"https://c.example/a.m3u8"},
     "drm":{"schemes":{"fairplay":{"certificateUrl":"https://c.example/c","licenseUrl":"https://l.example/k"}}},
     "videos":[{"type":"main","start":100,"duration":600,"annotations":[\(marker)]}]}
    """.utf8))!
}

@MainActor
private func withHistory(_ act: (WatchHistory, URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "history.json")
    try act(WatchHistory(file: file), file)
}

@Test func measuresThePlaceFromTheProgramme() {
    #expect(WatchPlace(time: 99, offer: offer()) == nil)
    #expect(WatchPlace(time: 160, offer: offer()) == WatchPlace(seconds: 60))
    #expect(WatchPlace(time: 680, offer: offer())?.isFinished == true)
    // Without credits marked, the last twentieth counts as the end.
    #expect(WatchPlace(time: 660, offer: offer(credits: false))?.isFinished == false)
    #expect(WatchPlace(time: 671, offer: offer(credits: false))?.isFinished == true)
}

@MainActor
@Test func carriesOnWhereThisMacStoppedAfterReopening() throws {
    try withHistory { history, file in
        #expect(history.applied(to: film()) == film())
        try history.record(WatchPlace(seconds: 150), of: film(), duration: 600)
        let again = WatchHistory(file: file).applied(to: film())
        #expect(again.position == 150)
        #expect(again.progress == 0.25)
        #expect(history.applied(to: film(edit: "other")).position == nil)
    }
}

@MainActor
@Test func startsOverWhatWasWatchedToTheEnd() throws {
    try withHistory { history, _ in
        try history.record(WatchPlace(seconds: 590, isFinished: true), of: film(position: 30, progress: 0.05), duration: 600)
        let again = history.applied(to: film(position: 30, progress: 0.05))
        #expect(again.position == nil)
        #expect(again.progress == 1)
    }
}

@MainActor
@Test func followsTheAccountOnlyWhenItHasMovedOn() throws {
    try withHistory { history, _ in
        let old = film(position: 30, progress: 0.05)
        try history.record(WatchPlace(seconds: 150), of: old, duration: 600)
        // The account still says what it said before, so this Mac knows better.
        #expect(history.applied(to: old).position == 150)
        // Watched further, or to the end, on another device.
        #expect(history.applied(to: film(position: 400, progress: 0.6)).position == 400)
        #expect(history.applied(to: film(progress: 1)).progress == 1)

        // The account accepted a report, and a later place never reached it.
        try history.noteAccepted(WatchPlace(seconds: 200.4), of: old)
        try history.record(WatchPlace(seconds: 260), of: old, duration: 600)
        #expect(history.applied(to: film(position: 200, progress: 0.3)).position == 260)
        // A page read before the report still says the old one.
        #expect(history.applied(to: old).position == 260)

        // Once carried on from here, a place from another device is known too.
        try history.record(WatchPlace(seconds: 450), of: film(position: 400, progress: 0.6), duration: 600)
        #expect(history.applied(to: film(position: 400, progress: 0.6)).position == 450)
    }
}

@MainActor
@Test func keepsProfilesApartAndRemembersTheOneInUse() throws {
    try withHistory { history, file in
        try history.use(profile: "p1")
        try history.record(WatchPlace(seconds: 150), of: film(), duration: 600)
        try history.use(profile: "p2")
        #expect(history.applied(to: film()).position == nil)
        try history.use(profile: "p1")
        #expect(WatchHistory(file: file).applied(to: film()).position == 150)
    }
}

@MainActor
@Test func forgetsTheOldestTitles() throws {
    try withHistory { history, _ in
        for number in 0...500 {
            try history.record(WatchPlace(seconds: 60), of: film(edit: String(number)), duration: 600,
                               now: Date(timeIntervalSince1970: Double(number)))
        }
        #expect(history.applied(to: film(edit: "0")).position == nil)
        #expect(history.applied(to: film(edit: "1")).position == 60)
        #expect(history.applied(to: film(edit: "500")).position == 60)
    }
}
