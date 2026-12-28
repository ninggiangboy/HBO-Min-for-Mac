import Foundation

/// A stream AVPlayer can play, as answered by the playback service.
public struct PlaybackOffer: Equatable, Sendable {
    public var manifest, certificate, license: URL
    /// Seconds of bumpers ahead of the programme inside the stream.
    public var programmeStart: Double
    /// The title's own audio language, as the service names it.
    public var audioLanguage: String?
    public var programmeDuration: Double?
    public var markers: [PlaybackMarker]
    /// When the keys stop working, if the service says so.
    public var keysExpire: Date?

    public init?(data: Data) {
        func link(_ value: Any?) -> URL? {
            (value as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let drm = json?["drm"] as? [String: Any]
        let fairplay = (drm?["schemes"] as? [String: Any])?["fairplay"] as? [String: Any]
        guard let manifest = link((json?["manifest"] as? [String: Any])?["url"]),
              manifest.pathExtension == "m3u8",
              let certificate = link(fairplay?["certificateUrl"]),
              let license = link(fairplay?["licenseUrl"])
        else { return nil }
        (self.manifest, self.certificate, self.license) = (manifest, certificate, license)
        keysExpire = (drm?["expirationDate"] as? String).flatMap {
            (try? Date($0, strategy: .iso8601)) ?? (try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        let videos = json?["videos"] as? [[String: Any]] ?? []
        let main = videos.first { $0["type"] as? String == "main" }
        programmeStart = main?["start"] as? Double ?? 0
        audioLanguage = (main?["defaultAudioSelection"] as? [String: Any])?["language"] as? String
        programmeDuration = main?["duration"] as? Double
        // The credits are listed twice, once to skip and once to move on.
        markers = (main?["annotations"] as? [[String: Any]] ?? []).compactMap(PlaybackMarker.init)
            .reduce(into: []) { kept, marker in
                if !kept.contains(marker) { kept.append(marker) }
            }
    }
}

/// A part of the stream the service marks, in seconds on the stream's own clock.
public struct PlaybackMarker: Equatable, Sendable {
    public enum Kind: Sendable { case intro, recap, credits }
    public var kind: Kind
    public var start, end: Double

    init?(_ raw: [String: Any]) {
        guard let start = raw["start"] as? Double, let end = raw["end"] as? Double, end > start else { return nil }
        switch (raw["type"] as? String, raw["secondaryType"] as? String) {
        case ("end-credits", _), (_, "end-credits"): kind = .credits
        case (_, "intro"): kind = .intro
        case (_, "recap"): kind = .recap
        default: return nil
        }
        (self.start, self.end) = (start, end)
    }
}
