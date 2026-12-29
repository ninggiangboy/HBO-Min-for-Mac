import Foundation

/// What is known about one audio or subtitle track.
public struct TrackOption: Equatable, Sendable {
    public var name: String
    public var language: String?
    /// True for tracks that also describe sounds or pictures.
    public var isDescriptive: Bool

    public init(name: String, language: String?, isDescriptive: Bool = false) {
        (self.name, self.language, self.isDescriptive) = (name, language, isDescriptive)
    }
}

/// Finds the track that comes closest to the one chosen last time. Titles name the same language
/// differently, such as "English" and "English CC".
public enum TrackChoice {
    /// The track with this name, or else the best one in the first of the languages there is.
    public static func index(in options: [TrackOption], name: String?, languages: [String]) -> Int? {
        if let name, let same = options.firstIndex(where: { $0.name == name }) { return same }
        for language in languages {
            let matches = options.indices.filter { base(options[$0].language) == base(language) }
            func rank(_ index: Int) -> Int {
                (options[index].language?.lowercased() == language.lowercased() ? 0 : 2)
                    + (options[index].isDescriptive ? 1 : 0)
            }
            if let best = matches.min(by: { rank($0) < rank($1) }) { return best }
        }
        return nil
    }

    /// The language without its region or script.
    private static func base(_ tag: String?) -> String? {
        tag.flatMap { Locale.Language(identifier: $0).languageCode?.identifier }
    }
}
