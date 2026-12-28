import HBOMinCore
import SwiftUI

/// The episodes the viewer can switch to while one is playing.
@MainActor @Observable
final class EpisodeBrowser {
    /// Nil until it has been read.
    private(set) var list: EpisodeList?
    /// The season chosen, which is on its way while `list` is nil.
    private(set) var season = ""
    private(set) var hasFailed = false
    /// The episode the keyboard is on, once the keyboard has been used.
    private(set) var cursor: Int?

    var marked: CatalogItem? {
        guard let cursor, let list, list.items.indices.contains(cursor) else { return nil }
        return list.items[cursor]
    }

    private let catalog: CatalogClient
    /// Kept while another season is being read.
    private(set) var seasons: SeasonPicker?
    private var playing: CatalogItem?
    private var task: Task<Void, Never>?

    init(catalog: CatalogClient) { self.catalog = catalog }

    /// Shows the season of the episode that is playing.
    func open(around item: CatalogItem) {
        cursor = nil
        playing = item
        if list?.items.contains(where: { $0.videoID == item.videoID }) == true { return }
        load { try await $0.episodes(around: item) }
    }

    /// Forgets what was read, since watching changes how far each episode has been watched.
    func reset() {
        task?.cancel()
        (list, seasons, season, playing, cursor, hasFailed) = (nil, nil, "", nil, nil, false)
    }

    func choose(season id: String) {
        guard id != season || hasFailed, let picker = seasons,
              let option = picker.options.first(where: { $0.id == id }) else { return }
        season = id
        load { EpisodeList(seasons: picker, season: id, items: try await $0.episodes(of: option, in: picker)) }
    }

    func retry() {
        if seasons != nil { choose(season: season) } else if let playing { open(around: playing) }
    }

    func moveSeason(by step: Int) {
        if let seasons { choose(season: seasons.neighbour(of: season, step: step)) }
    }

    /// The first move starts from the episode that is playing.
    func moveCursor(by step: Int) {
        guard let items = list?.items, !items.isEmpty else { return }
        let start = cursor ?? items.firstIndex { $0.videoID == playing?.videoID }
        cursor = start.map { min(max($0 + step, 0), items.count - 1) } ?? 0
    }

    private func load(_ read: @escaping (CatalogClient) async throws -> EpisodeList) {
        task?.cancel()
        (list, cursor, hasFailed) = (nil, nil, false)
        task = Task { [weak self, catalog] in
            let answer = try? await read(catalog)
            guard !Task.isCancelled, let self else { return }
            guard let answer else { return self.hasFailed = true }
            (self.list, self.seasons, self.season) = (answer, answer.seasons, answer.season)
        }
    }
}
