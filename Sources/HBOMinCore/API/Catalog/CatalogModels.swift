import Foundation

public struct CatalogItem: Identifiable, Hashable, Sendable {
    public enum Kind: Sendable { case series, movie, video, page }

    public var id: String
    public var kind: Kind
    public var title: String
    public var subtitle, summary: String?
    public var poster, landscape: URL?
    /// Catalog page that describes this item.
    public var route: String?
    /// Page that starts playback directly.
    public var watch: String?
    /// Watched fraction, 0 to 1.
    public var progress: Double?
    /// What the playback service is asked for.
    public var editID: String?
    /// The video that playing this item starts.
    public var videoID: String?
    /// The series or film that video belongs to, and whether it is an episode or a feature.
    public var showID, videoType: String?
    /// Where an episode is in its series.
    public var seasonNumber, episodeNumber: Int?
    /// Whether a series or film is in My List. Nil for anything that cannot be.
    public var isSaved: Bool?
    /// Seconds into the programme where the viewer stopped.
    public var position: Double?
    /// When a series or film first came out, and when the service got it.
    public var released, added: Date?
}

public struct SeasonPicker: Hashable, Sendable {
    public struct Option: Identifiable, Hashable, Sendable {
        public var id, label, parameter: String
        public var number: Int?
    }

    public var collectionID, mandatory, selected: String
    public var options: [Option]

    /// The season with this number, or the one the service shows first.
    public func option(numbered number: Int?) -> Option? {
        number.flatMap { number in options.first { $0.number == number } }
            ?? options.first { $0.id == selected } ?? options.first
    }

    /// The season `step` places from another, or that one again at either end.
    public func neighbour(of id: String, step: Int) -> String {
        guard let index = options.firstIndex(where: { $0.id == id }) else { return selected }
        return options[min(max(index + step, 0), options.count - 1)].id
    }
}

public struct Rail: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String?
    public var items: [CatalogItem]
    public var seasons: SeasonPicker?
    /// Request for the items of a row the page answer left empty.
    public var deferred: String?
    /// The service's own showcase row, shown large rather than as cards.
    public var featured = false
    /// True for a list of everything there is, which the service sends in the order of the titles.
    public var isAlphabetical = false
    /// The tab of the page the row is under, if any.
    public var tab: String?
    /// How many answers it takes to read the whole row.
    public var pageCount = 1
    /// How many items the service puts in one answer.
    var pageSize: Int?
    /// Query parts every request for this row needs: the service's own, and the search it is part of.
    var mandatory = "", filter = ""
    /// Tells rows of different searches apart, which can share an ID.
    public var search: String { filter }

    /// Takes over the query parts that an answer about the row alone may leave out.
    public mutating func inherit(_ other: Rail) {
        if mandatory.isEmpty { mandatory = other.mandatory }
        if filter.isEmpty { filter = other.filter }
    }
}

/// One of the people who share the account.
public struct Profile: Equatable, Sendable {
    public var id, name: String
}

/// The episodes of one season that can be played, for choosing another while one is playing.
public struct EpisodeList: Equatable, Sendable {
    /// Nil when the series does not offer a choice of season.
    public var seasons: SeasonPicker?
    /// The season the episodes are from, by the id it has in `seasons`.
    public var season = ""
    public var items: [CatalogItem]

    /// Items without an edit cannot be played, such as episodes still to come.
    public init(seasons: SeasonPicker? = nil, season: String = "", items: [CatalogItem]) {
        (self.seasons, self.season) = (seasons, season)
        self.items = items.filter { $0.editID != nil }
    }
}

public struct CatalogPage: Equatable, Sendable {
    /// A part of the page that the site shows on its own, such as only the films of a genre.
    public struct Tab: Identifiable, Equatable, Sendable {
        public var id, title: String
    }

    public var title: String?
    public var hero: CatalogItem?
    public var tabs: [Tab] = []
    public var rails: [Rail]
}
