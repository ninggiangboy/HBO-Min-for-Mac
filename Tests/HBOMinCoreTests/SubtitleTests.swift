import Foundation
import Testing
@testable import HBOMinCore

private func cues(_ text: String) -> [SubtitleCue] {
    SubtitleFile.cues(in: Data(text.utf8))
}

@Test func readsSubRipWithWindowsLineEndsAndStyling() {
    let file = "\u{FEFF}1\r\n00:00:01,500 --> 00:00:03,000\r\n<i>Xin chào</i>\r\n{\\an8}Dòng hai\r\n\r\n2\r\n01:00:04,000 --> 01:00:06,250\r\nI <3 you\r\n"
    #expect(cues(file) == [SubtitleCue(start: 1.5, end: 3, text: "Xin chào\nDòng hai"),
                           SubtitleCue(start: 3604, end: 3606.25, text: "I <3 you")])
}

@Test func readsWebVTTAndLeavesOutWhatIsNotText() {
    let file = """
    WEBVTT

    STYLE
    ::cue { color: red }

    NOTE a comment

    intro
    00:05.000 --> 00:07.000 line:80% align:center
    <v Anna>Tom &amp; <c.loud>Jerry</c>

    00:08.000 --> 00:09.000

    00:00:01.000 --> 00:00:02.000
    First
    """
    #expect(cues(file) == [SubtitleCue(start: 1, end: 2, text: "First"),
                           SubtitleCue(start: 5, end: 7, text: "Tom & Jerry")])
}

@Test func separatesCuesWithoutABlankLineBetweenThem() {
    let file = "1\n00:00:01,000 --> 00:00:02,000\nOne\n2\n00:00:03,000 --> 00:00:04,000\n1984\n\n3\n00:00:05,000 --> 00:00:06,000\n42"
    #expect(cues(file).map(\.text) == ["One", "1984", "42"])
}

@Test func readsFilesThatAreNotUnicode() throws {
    let utf16 = try #require("1\n00:00:01,000 --> 00:00:02,000\nĐược rồi".data(using: .utf16))
    #expect(SubtitleFile.cues(in: utf16).map(\.text) == ["Được rồi"])

    // "Được rồi, chúng ta phải đi ngay bây giờ!" in Windows-1258.
    var old = Data("1\n00:00:01,000 --> 00:00:02,000\n".utf8)
    old += [0xD0, 0xFD, 0xF5, 0xF2, 0x63, 0x20, 0x72, 0xF4, 0xCC, 0x69, 0x2C, 0x20, 0x63, 0x68, 0xFA, 0x6E, 0x67, 0x20,
            0x74, 0x61, 0x20, 0x70, 0x68, 0x61, 0xD2, 0x69, 0x20, 0xF0, 0x69, 0x20, 0x6E, 0x67, 0x61, 0x79, 0x20,
            0x62, 0xE2, 0x79, 0x20, 0x67, 0x69, 0xF5, 0xCC, 0x21]
    #expect(SubtitleFile.cues(in: old).map(\.text) == ["Được rồi, chúng ta phải đi ngay bây giờ!"])
}

@Test func refusesFilesWithoutSubtitles() {
    #expect(ImportedSubtitles(name: "a.srt", data: Data()) == nil)
    #expect(ImportedSubtitles(name: "a.srt", data: Data("just some text".utf8)) == nil)
    #expect(ImportedSubtitles(name: "a.srt", data: Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])) == nil)
}

@Test func showsWhatIsDueAndStacksOverlaps() throws {
    let file = "00:01.000 --> 00:05.000\nA\n\n00:03.000 --> 00:04.000\nB"
    var subtitles = try #require(ImportedSubtitles(name: "a.vtt", data: Data(file.utf8)))
    #expect(subtitles.text(at: 0.9) == nil)
    #expect(subtitles.text(at: 1) == "A")
    #expect(subtitles.text(at: 3.5) == "A\nB")
    #expect(subtitles.text(at: 4) == "A")
    #expect(subtitles.text(at: 5) == nil)
    subtitles.delay = 2
    #expect(subtitles.text(at: 1) == nil)
    #expect(subtitles.text(at: 6.5) == "A")
}

@Test func keepsSubtitlesPerTitleInsideItsFolder() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = SubtitleStore(folder: folder)
    var subtitles = try #require(ImportedSubtitles(name: "a.srt", data: Data("00:01.000 --> 00:05.000\nA".utf8)))
    subtitles.delay = -1.5
    subtitles.isShown = false
    #expect(store.load("../x") == nil)
    try store.save(subtitles, for: "../x")
    #expect(store.load("../x") == subtitles)
    #expect(store.load("other") == nil)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
}
