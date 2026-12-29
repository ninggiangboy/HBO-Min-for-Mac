import Foundation

public enum CatalogError: LocalizedError, Equatable {
    case signedOut, failed(Int)

    public var errorDescription: String? {
        switch self {
        case .signedOut: String(localized: "The library could not be read. Sign in, then try again.")
        case .failed(let status): String(localized: "The catalog server returned error \(String(status)).")
        }
    }
}

/// Reads the catalog and the account's profile, and keeps My List.
@MainActor
public struct CatalogClient {
    private static let attempts = 15

    private let transport: any ServiceTransport
    private let retryDelay: Duration

    public init(transport: any ServiceTransport, retryDelay: Duration = .seconds(1)) {
        (self.transport, self.retryDelay) = (transport, retryDelay)
    }

    public func page(_ path: String) async throws -> CatalogPage {
        let reply = try await get(path)
        guard reply.status == 200, var page = Catalog.page(from: reply.body)
        else { throw CatalogError.failed(reply.status) }
        let filter = CatalogPath.filter(in: path)
        for index in page.rails.indices { page.rails[index].filter = filter }
        return page
    }

    /// The items of a later answer of a row, where the first is number 1.
    public func items(of rail: Rail, page number: Int) async throws -> [CatalogItem] {
        try await page(CatalogPath.page(number, of: rail)).rails.first?.items ?? []
    }

    /// Every item of a long row, a few answers at a time.
    public func everything(in rail: Rail) async throws -> [CatalogItem] {
        var rail = rail
        rail.pageSize = CatalogPath.largestPage
        let first = try await page(CatalogPath.page(1, of: rail)).rails.first
        var answers = [1: first?.items ?? []]
        let count = first?.pageCount ?? 1
        for start in stride(from: 2, through: count, by: 4) {
            try await withThrowingTaskGroup(of: (Int, [CatalogItem]).self) { [rail] group in
                for number in start...min(start + 3, count) {
                    group.addTask { (number, try await items(of: rail, page: number)) }
                }
                for try await (number, items) in group { answers[number] = items }
            }
        }
        var seen = Set<String>()
        return answers.sorted { $0.key < $1.key }.flatMap(\.value).filter { seen.insert($0.id).inserted }
    }

    /// Every item of one season.
    public func episodes(of option: SeasonPicker.Option, in picker: SeasonPicker) async throws -> [CatalogItem] {
        let first = try await page(CatalogPath.season(picker, option: option)).rails.first
        var items = first?.items ?? []
        for number in 1..<max(first?.pageCount ?? 1, 1) {
            // What was read already is worth showing without the rest.
            guard let more = try? await page(CatalogPath.season(picker, option: option, page: number + 1)) else { break }
            items += (more.rails.first?.items ?? []).filter { new in !items.contains { $0.id == new.id } }
        }
        try Task.checkCancellation()
        return items
    }

    /// The season an episode is in, found through the page of its series.
    public func episodes(around episode: CatalogItem) async throws -> EpisodeList {
        guard let route = episode.route else { return EpisodeList(items: []) }
        let rails = try await page(CatalogPath.route(route)).rails
        if let picker = rails.lazy.compactMap(\.seasons).first,
           let option = picker.option(numbered: episode.seasonNumber) {
            return EpisodeList(seasons: picker, season: option.id, items: try await episodes(of: option, in: picker))
        }
        // Without a choice of season, the row is known by what is in it.
        let row = rails.first { $0.items.contains { $0.videoID != nil && $0.videoID == episode.videoID } }
            ?? rails.first { $0.items.contains { $0.videoType == "episode" } }
        return EpisodeList(items: row?.items ?? [])
    }

    /// The episode after this one, when there is one.
    public func video(after videoID: String) async -> CatalogItem? {
        guard let reply = try? await get(CatalogPath.nextVideos(after: videoID)), reply.status == 200
        else { return nil }
        return Catalog.videos(from: reply.body).first { $0.editID != nil }
    }

    /// The profile in use, when the account answers.
    public func profile() async -> Profile? {
        guard let user = try? await get(CatalogPath.account), user.status == 200,
              let profiles = try? await get(CatalogPath.profiles), profiles.status == 200
        else { return nil }
        return Catalog.profile(user: user.body, profiles: profiles.body)
    }

    /// Puts a series or film in My List, or takes it out. False when the service did not accept it.
    public func setSaved(_ saved: Bool, showID: String) async -> Bool {
        let path = CatalogPath.listed(showID: showID)
        let reply = saved ? await transport.post(path, body: "") : await transport.delete(path)
        return reply.map { 200..<300 ~= $0.status } ?? false
    }

    private func get(_ path: String) async throws -> ServiceReply {
        var reply: ServiceReply?
        // The call itself fails while the page is still loading.
        for attempt in 1...Self.attempts where reply == nil {
            reply = await transport.get(path)
            if reply == nil && attempt < Self.attempts { try await Task.sleep(for: retryDelay) }
        }
        try Task.checkCancellation()
        // Status 0 means the site never made a catalog call of its own: nobody is signed in.
        guard let reply, ![0, 401, 403].contains(reply.status) else { throw CatalogError.signedOut }
        return reply
    }
}
