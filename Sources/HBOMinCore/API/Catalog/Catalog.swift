import Foundation

/// Turns the catalog service's answers into the app's own models.
public enum Catalog {
    /// Reads a plain list of videos, such as the ones that follow another.
    public static func videos(from data: Data) -> [CatalogItem] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]]
        else { return [] }
        let graph = ResourceGraph(list + (json["included"] as? [[String: Any]] ?? []))
        return list.map(Resource.init).compactMap(graph.videoItem)
    }

    /// The profile the account says is selected.
    public static func profile(user: Data, profiles: Data) -> Profile? {
        func content(_ data: Data) -> Any? {
            (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["data"]
        }
        guard let user = content(user) as? [String: Any],
              let selected = Resource(user).string("selectedProfileId"),
              let list = content(profiles) as? [[String: Any]]
        else { return nil }
        return list.map(Resource.init).first { $0.id == selected }?.string("profileName")
            .map { Profile(id: selected, name: $0) }
    }

    /// Reads a route or collection answer from the catalog service.
    public static func page(from data: Data) -> CatalogPage? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let root = json["data"] as? [String: Any]
        else { return nil }
        let graph = ResourceGraph([root] + (json["included"] as? [[String: Any]] ?? []))

        var page = CatalogPage(rails: [])
        var collections: [Resource] = []
        if root["type"] as? String == "collection" {
            collections = [Resource(root)]
        } else if let target = graph.related(Resource(root), "target").first {
            page.title = target.string("title")
            collections = graph.related(target, "items").flatMap { graph.related($0, "collection") }
        }

        var seen: Set<String> = []
        func visit(_ collection: Resource, tab: String?) {
            guard seen.insert(collection.id).inserted else { return }
            var items: [CatalogItem] = []
            var nested: [Resource] = []
            for entry in graph.related(collection, "items") where entry.attributes["hidden"] as? Bool != true {
                nested += graph.related(entry, "collection")
                if let item = graph.item(entry), !items.contains(where: { $0.id == item.id }) {
                    items.append(item)
                }
            }
            let alias = collection.string("alias") ?? ""
            let seasons = graph.seasons(collection)
            // Carousel rows carry an internal label rather than a heading for viewers.
            let title = alias.contains("hero") ? nil : collection.string("title")
            let component = collection.attributes["component"] as? [String: Any]
            let isGrid = (component?["customAttributes"] as? [String: Any])?["grid"] as? Bool == true
            // Only the alias tells: the heading of such a row can be missing.
            let isAlphabetical = isGrid && alias.contains("a-z")
            var mandatory = component?["mandatoryParams"] as? String ?? ""
            if isAlphabetical {
                // With this part, the service answers with a few picks for the viewer instead of the list.
                mandatory = mandatory.split(separator: "&").filter { !$0.hasPrefix("pf[wpo.") }.joined(separator: "&")
            }
            var tab = tab
            if component?["id"] as? String == "tab", let title {
                page.tabs.append(.init(id: collection.id, title: title))
                tab = collection.id
            }
            if alias.hasSuffix("-hero") {
                page.hero = page.hero ?? items.first
            } else if !items.isEmpty || seasons != nil {
                page.rails.append(Rail(id: collection.id, title: title, items: items, seasons: seasons,
                                       featured: alias.contains("hero"), isAlphabetical: isAlphabetical, tab: tab,
                                       pageCount: collection.pageCount, pageSize: collection.pageSize,
                                       mandatory: mandatory))
            } else if nested.isEmpty, root["type"] as? String != "collection", component != nil {
                page.rails.append(Rail(id: collection.id, title: title, items: [],
                                       deferred: CatalogPath.collection(collection.id, mandatory),
                                       isAlphabetical: isAlphabetical, tab: tab, mandatory: mandatory))
            }
            nested.forEach { visit($0, tab: tab) }
        }
        collections.forEach { visit($0, tab: nil) }
        return page
    }
}
