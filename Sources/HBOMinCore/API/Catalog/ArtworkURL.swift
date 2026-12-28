import Foundation

public enum ArtworkURL {
    /// The image server answers only these widths; any other is rejected.
    static let widths = [300, 600, 1080, 1280]

    public static func sized(_ url: URL, pixels: Int) -> URL {
        let width = widths.first { $0 >= pixels } ?? widths[widths.count - 1]
        return url.appending(queryItems: [URLQueryItem(name: "w", value: String(width))])
    }
}
