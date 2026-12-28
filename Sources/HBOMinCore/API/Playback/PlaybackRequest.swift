import Foundation

/// The playback request made as an Apple TV. The web profile is only offered 720p in a
/// format AVPlayer cannot read; this one is offered protected HLS.
/// `hbomax` in here is what the service calls itself, not the name of this app.
public enum PlaybackRequest {
    static let appVersion = "22.2.1"
    public static let clientHeader = "TVOS:18.0:hbomax:\(appVersion)"
    /// `{client}` and the body's `{deviceId}` are filled in the page from the ids it already sends.
    public static let deviceHeader = "hbomax/\(appVersion) (Apple/AppleTV14,1; tvOS/18.0; {client})"

    public static func body(editID: String, sessionID: String = UUID().uuidString.lowercased()) throws -> String {
        let limits: [String: Any] = ["framerate": ["max": 60, "min": 0], "width": ["max": 3840, "min": 0],
                                     "height": ["max": 2160, "min": 0]]
        func video(_ codec: String, _ profiles: [String]) -> [String: Any] {
            ["codec": codec, "profiles": profiles, "maxLevel": "5.2", "levelConstraints": limits]
        }
        let hdr = ["dolbyvision5", "dolbyvision8", "hdr10", "hdr10plus"]
        let size = ["width": 3840, "height": 2160]
        let request: [String: Any] = [
            "appBundle": "hbomax",
            "applicationSessionId": sessionID,
            "playbackSessionId": sessionID,
            "editId": editID,
            "consumptionType": "streaming",
            "playbackContext": "watch",
            "firstPlay": true,
            "gdpr": false,
            "features": ["mlp"],
            "userPreferences": ["uiLanguage": "en-US", "videoQuality": "best",
                                "text": ["enabled": true, "language": "vi", "type": "subtitles"]],
            "capabilities": [
                "codecs": [
                    "audio": ["decoders": [["codec": "aac", "profiles": ["lc", "hev", "hev2"]],
                                           ["codec": "ac3", "profiles": []], ["codec": "eac3", "profiles": []]]],
                    "video": ["decoders": [video("h264", ["high", "main", "baseline"]),
                                           video("h265", ["main10", "main"])],
                              "hdrFormats": hdr],
                ],
                "contentProtection": ["contentDecryptionModules": [["drmKeySystem": "fairplay",
                                                                    "maxSecurityLevel": "main"]]],
                "devicePlatform": [
                    "memory": ["allocatedMemory": 0, "freeAvailableMemory": Int32.max],
                    "network": ["capabilities": ["protocols": ["http": ["byteRangeRequests": true]]],
                                "lastKnownStatus": ["networkTransportType": "unknown"]],
                    "videoSink": ["capabilities": ["colorGamuts": ["standard", "wide"], "hdrFormats": hdr],
                                  "lastKnownStatus": size],
                ],
                "manifests": ["formats": ["hls": [String: Any]()]],
            ],
            "deviceInfo": ["platform": "TVOS", "make": "Apple", "model": "AppleTV14,1", "deviceType": "tv",
                           "os": ["name": "tvOS", "version": "18.0"],
                           "deviceId": "{deviceId}",
                           // The service rejects a player that does not name itself.
                           "player": ["playerView": size,
                                      "sdk": ["name": "Beam Player Desktop", "version": "22.2.2"],
                                      "mediaEngine": ["name": "GLUON_BROWSER", "version": "12.1.0",
                                                      "labsConfigVersion": ""]]],
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
    }
}
