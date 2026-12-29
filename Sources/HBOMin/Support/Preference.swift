import Foundation

/// Keys of everything the app remembers between launches. The text is what is stored on disk, so
/// changing it loses the viewer's setting.
enum Preference {
    static let floatOnTop = "floatOnTop"
    static let showsGenres = "showsGenres"
    /// On unless the viewer turns it off.
    static let syncProgress = "syncProgress"
    static let volume = "volume"
    static let subtitleSize = "subtitleSize"
    static let subtitleTrack = "subtitleTrack"
    static let audioTrack = "audioTrack"
    /// Languages of the last tracks chosen, for titles that name their tracks differently. They stay
    /// when subtitles are turned off, so they can be turned on again.
    static let subtitleLanguage = "subtitleLanguage"
    static let audioLanguage = "audioLanguage"
    /// Shows the title's own subtitles together with those from a file.
    static let dualSubtitles = "dualSubtitles"

    /// Values for settings the viewer has not touched, where they are not simply off. Call at launch.
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [syncProgress: true])
    }
}
