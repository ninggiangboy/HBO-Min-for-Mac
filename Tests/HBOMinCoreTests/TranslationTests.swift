import Foundation
import Testing

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The kinds of value a text expects, in the order they are passed.
private func placeholders(_ text: String) -> [String] {
    text.matches(of: /%(?:(\d+)\$)?(@|lld)/).enumerated()
        .map { (Int($1.output.1 ?? "") ?? $0 + 1, String($1.output.2)) }
        .sorted { $0.0 < $1.0 }
        .map(\.1)
}

/// A translation that expects other values than its key would show garbage or crash.
@Test func translationsExpectTheSameValuesAsTheirKeys() throws {
    let file = resources.appending(path: "vi.lproj/Localizable.strings")
    let table = try #require(NSDictionary(contentsOf: file) as? [String: String])
    #expect(!table.isEmpty)
    for (key, text) in table {
        #expect(!text.isEmpty)
        #expect(placeholders(text) == placeholders(key), "\(key)")
    }
}

@Test func readsVietnameseText() throws {
    let bundle = try #require(Bundle(url: resources.appending(path: "vi.lproj")))
    #expect(String(localized: "Season \("2"), episode \("3")", bundle: bundle) == "Mùa 2, tập 3")
}
