import HBOMinCore
import SwiftUI

/// The settings that matter from the sofa. Each is one line whose value changes in place.
@MainActor @Observable
final class TVSettings {
    struct Line {
        var title: LocalizedStringKey
        var value: String
        /// Changes to the value this many places further, going around at either end.
        var change: (Int) -> Void
    }

    /// How much larger everything is drawn than on a screen of 1920 by 1080 points seen from the sofa.
    static let scales: [(percent: Int, name: String)] = [
        (100, String(localized: "Medium")), (115, String(localized: "Large")), (130, String(localized: "Extra Large")),
    ]

    private(set) var chosen = 0
    private(set) var scale = UserDefaults.standard.integer(forKey: Preference.tvScale)
    private let native: NativePlayer
    private let launchLanguage = AppLanguage.chosen
    private var autoplayNext = UserDefaults.standard.bool(forKey: Preference.autoplayNext)
    private var autoSkip = UserDefaults.standard.bool(forKey: Preference.autoSkip)
    private var skipSeconds = SkipStep.seconds
    private var language = AppLanguage.chosen

    init(native: NativePlayer) { self.native = native }

    /// True once the language has been changed to one the app is not running in yet.
    var waitsForLanguage: Bool { language != launchLanguage }

    var lines: [Line] {
        [
            toggle("Play Next Episode Automatically", autoplayNext) { [self] in
                autoplayNext = $0
                UserDefaults.standard.set($0, forKey: Preference.autoplayNext)
            },
            toggle("Skip Intros and Recaps Automatically", autoSkip) { [self] in
                autoSkip = $0
                UserDefaults.standard.set($0, forKey: Preference.autoSkip)
            },
            line("Back and Forward By", SkipStep.choices.map { ($0, String(localized: "\($0) seconds")) }, skipSeconds) { [self] in
                skipSeconds = $0
                UserDefaults.standard.set($0, forKey: Preference.skipSeconds)
            },
            line("Subtitle Size", NativePlayer.subtitleSizes, native.subtitleSize) { [self] in native.subtitleSize = $0 },
            line("Interface Size", Self.scales.map { ($0.percent, $0.name) }, scale) { [self] in
                scale = $0
                UserDefaults.standard.set($0, forKey: Preference.tvScale)
            },
            line("Language", AppLanguage.allCases.map { ($0, $0.name) }, language) { [self] in
                language = $0
                AppLanguage.chosen = $0
            },
        ]
    }

    func handle(_ command: RemoteCommand) {
        let lines = lines
        switch command {
        case .up: chosen = max(chosen - 1, 0)
        case .down: chosen = min(chosen + 1, lines.count - 1)
        case .left: lines[chosen].change(-1)
        case .right, .select: lines[chosen].change(1)
        default: break
        }
    }

    /// Chooses a line and changes it, as a click on it does.
    func choose(_ index: Int) {
        chosen = index
        lines[index].change(1)
    }

    private func toggle(_ title: LocalizedStringKey, _ value: Bool, set: @escaping (Bool) -> Void) -> Line {
        line(title, [(true, String(localized: "On")), (false, String(localized: "Off"))], value, set: set)
    }

    private func line<Value: Equatable>(_ title: LocalizedStringKey, _ choices: [(Value, String)], _ value: Value,
                                        set: @escaping (Value) -> Void) -> Line {
        let index = choices.firstIndex { $0.0 == value } ?? 0
        return Line(title: title, value: choices[index].1) { step in
            set(choices[(index + step + choices.count) % choices.count].0)
        }
    }
}
