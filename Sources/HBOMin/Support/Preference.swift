import Foundation

/// Keys of everything the app remembers between launches. The text is what is stored on disk, so
/// changing it loses the viewer's setting.
enum Preference {
    static let appearance = "appearance"
    static let floatOnTop = "floatOnTop"
    static let showsGenres = "showsGenres"
    /// The page of the Settings window that was open last.
    static let settingsTab = "settingsTab"
    /// On unless the viewer turns it off.
    static let syncProgress = "syncProgress"
    /// Starts the next episode by itself when one ends.
    static let autoplayNext = "autoplayNext"
    /// Skips intros and recaps without asking.
    static let autoSkip = "autoSkip"
    /// How far one press goes back or forward.
    static let skipSeconds = "skipSeconds"
    /// The speed films start with after the app opens.
    static let defaultSpeed = "defaultSpeed"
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
    /// True while the app is in TV mode, which it then also opens in.
    static let tvMode = "tvMode"
    /// How large TV mode is drawn, in percent.
    static let tvScale = "tvScale"

    /// Values for settings the viewer has not touched. Call at launch. `@AppStorage` needs the same
    /// value where it is declared.
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [syncProgress: true, autoplayNext: true,
                                                  skipSeconds: 10, defaultSpeed: 1.0, tvScale: 100])
    }
}

/// The choices for how far one press goes back or forward. Each has a system symbol of its own.
enum SkipStep {
    static let choices = [5, 10, 15, 30]

    static var seconds: Int { valid(UserDefaults.standard.integer(forKey: Preference.skipSeconds)) }

    static func valid(_ seconds: Int) -> Int { choices.contains(seconds) ? seconds : 10 }
}
