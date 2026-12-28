import Foundation

/// The language of the interface. Stored where System Settings keeps its own per-app choice, so the
/// two always agree. macOS reads it at launch, so a change applies the next time the app opens.
enum AppLanguage: String, CaseIterable {
    case system, english = "en", vietnamese = "vi"

    private static let key = "AppleLanguages"

    /// The language the app is running in now.
    static var locale: Locale { Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en") }

    /// What was chosen for this app alone, leaving out the system's list.
    static var chosen: Self {
        get {
            let own = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain)
            guard let first = (own?[key] as? [String])?.first,
                  let code = Locale.Language(identifier: first).languageCode?.identifier
            else { return .system }
            return Self(rawValue: code) ?? .system
        }
        set {
            if newValue == .system {
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                UserDefaults.standard.set([newValue.rawValue], forKey: key)
            }
        }
    }

    /// Languages carry their own names, so they can be found from any other language.
    var name: String {
        switch self {
        case .system: String(localized: "Same as System")
        case .english: "English"
        case .vietnamese: "Tiếng Việt"
        }
    }
}
