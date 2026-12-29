import Foundation

/// Where the viewer got to in one title.
public struct WatchPlace: Codable, Equatable, Sendable {
    /// Seconds into the programme.
    public var seconds: Double
    public var isFinished: Bool

    public init(seconds: Double, isFinished: Bool = false) {
        (self.seconds, self.isFinished) = (seconds, isFinished)
    }

    /// `time` is on the stream's clock. Nil before the programme starts, so a kept place is never
    /// overwritten by the bumpers ahead of it.
    public init?(time: Double, offer: PlaybackOffer) {
        guard time.isFinite, time >= offer.programmeStart else { return nil }
        let credits = offer.markers.first { $0.kind == .credits }?.start
            ?? offer.programmeDuration.map { offer.programmeStart + $0 * 0.95 }
        self.init(seconds: time - offer.programmeStart, isFinished: credits.map { time >= $0 } ?? false)
    }

    /// The service rounds what it is told, so a small difference is not another place.
    func matches(_ other: Self) -> Bool {
        isFinished == other.isFinished && (isFinished || abs(seconds - other.seconds) < 2)
    }
}

extension CatalogItem {
    /// Where the account says the viewer stopped. Nil when it says nothing.
    var accountPlace: WatchPlace? {
        if let progress, progress >= 1 { return WatchPlace(seconds: 0, isFinished: true) }
        return position.map { WatchPlace(seconds: $0) }
    }
}

/// Where each title was left on this Mac, so it carries on from there even when nothing is saved to
/// the account. Kept apart for each profile, by edit, since each cut of a title has its own timing.
@MainActor
public final class WatchHistory {
    private struct Entry: Codable {
        var place: WatchPlace
        var duration: Double?
        /// What the account has said about this title, or accepted from here. When it says anything
        /// else, the title was watched on another device since. A page read a while ago may still
        /// hold an older one of these.
        var account: [WatchPlace] = []
        var date: Date

        mutating func note(_ place: WatchPlace) {
            if !account.contains(where: place.matches) { account = account.suffix(99) + [place] }
        }
    }

    private struct Contents: Codable {
        var profile = ""
        var titles: [String: [String: Entry]] = [:]
    }

    /// Titles kept for each profile. The ones left longest ago are forgotten first.
    private static let limit = 500

    private let file: URL
    private var contents: Contents
    private var titles: [String: Entry] { contents.titles[contents.profile] ?? [:] }

    public init(file: URL) {
        self.file = file
        contents = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Contents.self, from: $0) } ?? Contents()
    }

    /// The profile in use, remembered so a title can be opened before the account has answered.
    public func use(profile: String) throws {
        guard profile != contents.profile else { return }
        contents.profile = profile
        try save()
    }

    /// `item` must be as the service described it, not as `applied(to:)` returned it.
    public func record(_ place: WatchPlace, of item: CatalogItem, duration: Double?, now: Date = .now) throws {
        guard let editID = item.editID else { return }
        var titles = titles
        var entry = Entry(place: place, duration: duration, account: titles[editID]?.account ?? [], date: now)
        item.accountPlace.map { entry.note($0) }
        titles[editID] = entry
        if titles.count > Self.limit, let oldest = titles.min(by: { $0.value.date < $1.value.date }) {
            titles[oldest.key] = nil
        }
        contents.titles[contents.profile] = titles
        try save()
    }

    /// Notes a place the account has accepted from here.
    public func noteAccepted(_ place: WatchPlace, of item: CatalogItem) throws {
        guard let editID = item.editID, var entry = titles[editID] else { return }
        entry.note(place)
        contents.titles[contents.profile, default: [:]][editID] = entry
        try save()
    }

    /// The item with the place kept here, unless the account has heard of another one since.
    public func applied(to item: CatalogItem) -> CatalogItem {
        guard let editID = item.editID, let entry = titles[editID] else { return item }
        if let account = item.accountPlace, !entry.account.contains(where: account.matches) { return item }
        var item = item
        if entry.place.isFinished {
            (item.position, item.progress) = (nil, 1)
        } else {
            item.position = entry.place.seconds
            // Just short of 1, which would mean it has been watched to the end.
            item.progress = entry.duration.flatMap { $0 > 0 ? min(entry.place.seconds / $0, 0.99) : nil }
        }
        return item
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(contents).write(to: file, options: .atomic)
    }
}
