import Foundation

/// What the app writes down for diagnosis. Never pass addresses with a path or query, tokens, or
/// anything else that could identify the account.
@MainActor
enum AppLog {
    /// One timestamped line about playback or page loading.
    static func playback(_ line: String) {
        AppFiles.append("\(Date.now.ISO8601Format()) \(line)", to: "playback.log")
    }

    /// One redacted API sample, as a line of JSON.
    static func capture(_ line: String) {
        AppFiles.append(line, to: "api-capture.jsonl")
    }
}
