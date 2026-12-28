import Foundation

/// Addresses of the catalog service's answers.
public enum CatalogPath {
    static let account = "/users/me"
    static let profiles = "/users/me/profiles"
    private static let decorators = "include=default&decorators=viewingHistory,isFavorite,contentAction,badges"

    public static func route(_ route: String) -> String {
        "/cms/routes\(route)?\(decorators)&page%5Bitems.size%5D=20"
    }

    public static func search(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics
        let query = text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return route("/search/result") + "&contentFilter%5Bquery%5D=\(query)"
    }

    /// `extra` holds query parts such as `pf[show.id]=x`, as the service supplies them.
    public static func collection(_ id: String, _ extra: String...) -> String {
        let query = extra.filter { !$0.isEmpty }
            .map { $0.replacingOccurrences(of: "[", with: "%5B").replacingOccurrences(of: "]", with: "%5D") }
        return (["/cms/collections/\(id)?\(decorators)"] + query).joined(separator: "&")
    }

    public static func nextVideos(after videoID: String) -> String {
        "/cms/recommendations/nextVideos?algorithm=naturalNext&videoId=\(videoID)"
            // This endpoint refuses some decorators the other catalog requests use.
            + "&include=default&decorators=viewingHistory&page%5Bsize%5D=1"
    }

    static func listed(showID: String) -> String { "/my-list/show/\(showID)" }

    /// `page` counts from 1.
    public static func season(_ picker: SeasonPicker, option: SeasonPicker.Option, page: Int = 1) -> String {
        collection(picker.collectionID, picker.mandatory, option.parameter,
                   page > 1 ? "page[items.number]=\(page)" : "")
    }
}
