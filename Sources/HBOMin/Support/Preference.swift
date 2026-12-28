/// Keys of everything the app remembers between launches. The text is what is stored on disk, so
/// changing it loses the viewer's setting.
enum Preference {
    static let floatOnTop = "floatOnTop"
    static let showsGenres = "showsGenres"
    /// Off until the viewer turns it on, because it changes what the account remembers.
    static let syncProgress = "syncProgress"
    static let volume = "volume"
    static let subtitleSize = "subtitleSize"
    static let subtitleTrack = "subtitleTrack"
    static let audioTrack = "audioTrack"
}
