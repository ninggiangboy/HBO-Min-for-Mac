import Foundation

/// Where the viewer has got to, in the form the service records it.
public enum ProgressReport {
    public static let path = "/markers/any/markers/v1/markers"

    /// `time` is on the stream's clock. Nothing is reported before the programme starts, so a
    /// saved position is never overwritten by the bumpers ahead of it.
    public static func body(item: CatalogItem, offer: PlaybackOffer, time: Double,
                            appSession: String, playbackSession: String, now: Date = .now) -> String? {
        guard let videoID = item.videoID, let editID = item.editID, let showID = item.showID,
              let videoType = item.videoType, let duration = offer.programmeDuration,
              time.isFinite, time >= offer.programmeStart
        else { return nil }
        func seconds(_ value: Double) -> Double { (min(max(value, 0), duration) * 1000).rounded() / 1000 }
        let credits = offer.markers.first { $0.kind == .credits }?.start
        let report: [String: Any] = [
            "appSessionId": appSession,
            "playbackSessionId": playbackSession,
            "creationTimeEpochMs": Int(now.timeIntervalSince1970 * 1000),
            "editId": editID,
            "programId": videoID,
            "showId": showID,
            "videoType": videoType,
            "playableStatus": "VOD",
            "positionSec": seconds(time - offer.programmeStart),
            "creditsStartTimeSec": seconds(credits.map { $0 - offer.programmeStart } ?? duration),
            "mainContentDurationSec": duration,
            "runtimeSec": duration,
        ]
        return (try? JSONSerialization.data(withJSONObject: report)).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Seconds the service asks to wait before the next report, kept within reason.
    public static func nextInterval(from reply: Data) -> Double? {
        let json = try? JSONSerialization.jsonObject(with: reply) as? [String: Any]
        return (json?["nextUpdateSec"] as? Double).map { min(max($0, 10), 120) }
    }
}
