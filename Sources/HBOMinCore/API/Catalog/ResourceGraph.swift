import Foundation

/// One entry of a JSON:API answer.
struct Resource {
    let raw: [String: Any]
    init(_ raw: [String: Any]) { self.raw = raw }
    var type: String { raw["type"] as? String ?? "" }
    var id: String { raw["id"] as? String ?? "" }
    var attributes: [String: Any] { raw["attributes"] as? [String: Any] ?? [:] }
    func string(_ key: String) -> String? {
        (attributes[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
    func date(_ key: String) -> Date? { string(key).flatMap { try? Date($0, strategy: .iso8601) } }
    /// How many answers the items of a collection are spread over.
    var pageCount: Int { (raw["meta"] as? [String: Any])?["itemsTotalPages"] as? Int ?? 1 }
    /// How many of them one answer holds.
    var pageSize: Int? { (raw["meta"] as? [String: Any])?["itemsPageSize"] as? Int }
}

/// The entries of one answer, with the references between them resolved.
struct ResourceGraph {
    private var index: [String: Resource] = [:]

    init(_ resources: [[String: Any]]) {
        for resource in resources.map(Resource.init) {
            index[resource.type + ":" + resource.id] = resource
        }
    }

    func related(_ resource: Resource, _ name: String) -> [Resource] {
        let relationships = resource.raw["relationships"] as? [String: Any]
        let value = (relationships?[name] as? [String: Any])?["data"]
        let references = value as? [[String: Any]] ?? (value as? [String: Any]).map { [$0] } ?? []
        return references.compactMap { index["\($0["type"] ?? ""):\($0["id"] ?? "")"] }
    }

    func reference(_ resource: Resource, _ name: String) -> String? {
        let relationships = resource.raw["relationships"] as? [String: Any]
        return ((relationships?[name] as? [String: Any])?["data"] as? [String: Any])?["id"] as? String
    }

    func item(_ entry: Resource) -> CatalogItem? {
        var item: CatalogItem?
        if let video = related(entry, "video").first {
            item = videoItem(video)
        } else if let show = related(entry, "show").first {
            item = showItem(show)
        } else if let link = related(entry, "link").first {
            item = linkItem(link)
        }
        // A title card may name the episode or feature that playing it would start.
        if item?.editID == nil, let video = related(entry, "activeVideoForShow").first,
           let active = videoItem(video) {
            item?.editID = active.editID
            item?.videoID = active.videoID
            if let showID = active.showID { item?.showID = showID }
            item?.videoType = active.videoType
            item?.seasonNumber = active.seasonNumber
            item?.episodeNumber = active.episodeNumber
            item?.position = active.position
        }
        if item?.watch == nil {
            let action = watchPath(related(entry, "userActions").compactMap { $0.string("url") })
            item?.watch = action
        }
        return item
    }

    private func showItem(_ show: Resource) -> CatalogItem? {
        guard let title = show.string("name") else { return nil }
        let images = related(show, "images")
        return CatalogItem(
            id: "show:" + show.id,
            kind: show.string("showType") == "MOVIE" ? .movie : .series,
            title: title,
            summary: show.string("longDescription") ?? show.string("description"),
            poster: image(images, ["poster-with-logo", "cover-artwork", "default"]),
            landscape: image(images, ["default", "cover-artwork-horizontal", "default-wide"]),
            route: related(show, "routes").first?.string("url"),
            showID: show.id,
            isSaved: show.attributes["isFavorite"] as? Bool,
            released: show.date("premiereDate"),
            added: show.date("firstAvailableDate"))
    }

    func videoItem(_ video: Resource) -> CatalogItem? {
        guard let name = video.string("name") else { return nil }
        let show = related(video, "show").first
        let images = related(video, "images")
        let showImages = show.map { related($0, "images") } ?? []
        let edit = related(video, "edit").first
        let seasonNumber = video.attributes["seasonNumber"] as? Int
        let episodeNumber = video.attributes["episodeNumber"] as? Int
        let episode: String? = if let season = seasonNumber, let number = episodeNumber {
            String(localized: "Season \(String(season)), episode \(String(number))")
        } else {
            nil
        }
        let showName = show?.string("name")
        let isEpisode = video.string("videoType") == "EPISODE"

        var progress: Double?
        var stopped: Double?
        if let history = video.attributes["viewingHistory"] as? [String: Any] {
            if history["completed"] as? Bool == true {
                progress = 1
            } else if let position = history["position"] as? Double, position > 0 {
                // Both the position and the edit's duration arrive in milliseconds.
                stopped = position / 1000
                if let duration = edit?.attributes["duration"] as? Double, duration > 0 {
                    progress = min(position / duration, 1)
                }
            }
        }

        let routes = (edit.map { related($0, "routes") } ?? []) + related(video, "routes")
        return CatalogItem(
            id: "video:" + video.id,
            kind: .video,
            title: isEpisode ? name : showName ?? name,
            subtitle: [episode, isEpisode ? showName : nil].compactMap { $0 }.joined(separator: " · "),
            summary: video.string("description") ?? video.string("longDescription"),
            poster: image(showImages, ["poster-with-logo", "default"]),
            landscape: image(images, ["default", "cover-artwork-horizontal"])
                ?? image(showImages, ["default", "cover-artwork-horizontal"]),
            route: show.flatMap { related($0, "routes").first?.string("url") },
            watch: watchPath(routes.compactMap { $0.string("url") }),
            progress: progress,
            editID: edit?.id,
            videoID: video.id,
            // Taken from the reference, so it is known even when the show itself is not sent.
            showID: reference(video, "show"),
            videoType: video.string("videoType")?.lowercased(),
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            position: stopped)
    }

    private func linkItem(_ link: Resource) -> CatalogItem? {
        guard let title = link.string("title") ?? link.string("name"),
              let route = related(link, "linkedContentRoutes").first?.string("url")
        else { return nil }
        let images = related(link, "images")
        let art = image(images, ["default", "cover-artwork-horizontal", "poster-with-logo"])
        return CatalogItem(id: "link:" + link.id, kind: .page, title: title,
                           poster: art, landscape: art, route: route)
    }

    private func watchPath(_ urls: [String]) -> String? {
        urls.first { $0.hasPrefix("/video/watch/") }
    }

    private func image(_ images: [Resource], _ kinds: [String]) -> URL? {
        for kind in kinds {
            if let source = images.first(where: { $0.string("kind") == kind })?.string("src"),
               let url = URL(string: source), url.scheme == "https" {
                return url
            }
        }
        return nil
    }

    func seasons(_ collection: Resource) -> SeasonPicker? {
        guard let component = collection.attributes["component"] as? [String: Any],
              let filter = (component["filters"] as? [[String: Any]])?
                  .first(where: { $0["id"] as? String == "seasonNumber" }),
              let raw = filter["options"] as? [[String: Any]]
        else { return nil }
        let options = raw.compactMap { option -> SeasonPicker.Option? in
            guard let id = option["id"] as? String, let parameter = option["parameter"] as? String
            else { return nil }
            let value = option["value"] as? String ?? id
            return .init(id: id, label: String(localized: "Season \(value)"), parameter: parameter, number: Int(value))
        }
        guard !options.isEmpty else { return nil }
        let selected = (filter["initiallySelectedOptionIds"] as? [String])?.first
        return SeasonPicker(collectionID: collection.id,
                            mandatory: component["mandatoryParams"] as? String ?? "",
                            selected: selected ?? options[0].id, options: options)
    }
}
