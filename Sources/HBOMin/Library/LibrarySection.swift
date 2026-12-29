import Foundation

/// The entries of the sidebar. Their routes are fixed here and can go stale when the service changes them.
enum LibrarySection {
    case search
    case home
    case movies
    case series
    case hbo
    case categories
    case saved
    case action
    case comedy
    case drama
    case crime
    case fantasy
    case horror
    case family
    case adultAnimation
    case documentaries
    case science
    case audioDescription

    static let genres: [Self] = [.action, .comedy, .drama, .crime, .fantasy, .horror, .family, .adultAnimation,
                                 .documentaries, .science, .audioDescription]

    /// The entry that leads to a route, for a page reached some other way.
    static func leading(to route: String) -> Self? { (genres + [.categories]).first { $0.route == route } }

    /// The name in the app's language.
    var title: String {
        switch self {
        case .search: String(localized: "Search")
        case .home: String(localized: "Home")
        case .movies: String(localized: "Movies")
        case .series: String(localized: "Series")
        case .hbo: "HBO"
        case .categories: String(localized: "Categories")
        case .saved: String(localized: "My List")
        case .action: String(localized: "Action")
        case .comedy: String(localized: "Comedy")
        case .drama: String(localized: "Drama")
        case .crime: String(localized: "Crime")
        case .fantasy: String(localized: "Fantasy & Sci-Fi")
        case .horror: String(localized: "Horror")
        case .family: String(localized: "Kids & Family")
        case .adultAnimation: String(localized: "Adult Animation")
        case .documentaries: String(localized: "Documentaries")
        case .science: String(localized: "Science & Nature")
        case .audioDescription: String(localized: "Audio Description")
        }
    }

    var icon: String {
        switch self {
        case .search: "magnifyingglass"
        case .home: "house"
        case .movies: "film"
        case .series: "tv"
        case .hbo: "sparkles.tv"
        case .categories: "square.grid.2x2"
        case .saved: "bookmark"
        case .action: "flame"
        case .comedy: "popcorn"
        case .drama: "quote.bubble"
        case .crime: "light.beacon.max"
        case .fantasy: "wand.and.stars"
        case .horror: "moon.stars"
        case .family: "figure.and.child.holdinghands"
        case .adultAnimation: "paintpalette"
        case .documentaries: "video"
        case .science: "leaf"
        case .audioDescription: "ear"
        }
    }

    /// The catalog page behind this entry, as the service's own menu or its Categories page links it. Search has none.
    var route: String? {
        switch self {
        case .search: nil
        case .home: "/home"
        case .movies: "/movies"
        case .series: "/series"
        case .hbo: "/channel/c0d1f27a-e2f8-4b3c-bf3c-ed0c4e258093"
        case .categories: "/categories"
        case .saved: "/my-stuff"
        case .action: "/genre/action"
        case .comedy: "/genre/comedy"
        case .drama: "/genre/drama"
        case .crime: "/genre/crime"
        case .fantasy: "/genre/fantasy-sci-fi"
        case .horror: "/genre/horror"
        case .family: "/genre/kids-family"
        case .adultAnimation: "/genre/adult-animation"
        case .documentaries: "/genre/docs-news"
        case .science: "/genre/science-nature"
        case .audioDescription: "/audio-description"
        }
    }
}
