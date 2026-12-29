import AVFoundation
import HBOMinCore

/// Puts back the subtitle and audio tracks chosen last time, and remembers new choices.
@MainActor
final class TrackMemory {
    private static let off = "off"
    private static let kinds: [(characteristic: AVMediaCharacteristic, key: String, languageKey: String)] =
        [(.legible, Preference.subtitleTrack, Preference.subtitleLanguage),
         (.audible, Preference.audioTrack, Preference.audioLanguage)]

    private let item: AVPlayerItem
    private let audioLanguage: String?
    /// What was selected last time it was looked at, so only real changes are saved.
    private var selected: [String: String] = [:]
    private var observer: (any NSObjectProtocol)?
    private var restored = false
    /// True while the subtitle track is off only because subtitles from a file take its place.
    var ignoresSubtitles = false

    init(item: AVPlayerItem, player: AVPlayer, audioLanguage: String?) {
        (self.item, self.audioLanguage) = (item, audioLanguage)
        // The system's own criteria would otherwise override the restored choice.
        player.appliesMediaSelectionCriteriaAutomatically = false
    }

    /// Call once the item is ready. Choices are only recorded after this, so defaults are not.
    func restore() async {
        guard !restored else { return }
        restored = true
        for (characteristic, key, languageKey) in Self.kinds {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: characteristic) else { continue }
            let saved = UserDefaults.standard.string(forKey: key)
            if saved == Self.off {
                item.select(nil, in: group)
            } else if let option = Self.preferred(characteristic, among: group.options, titleLanguage: audioLanguage) {
                item.select(option, in: group)
                // Choices from before languages were kept have only a name.
                if Self.name(option) == saved, UserDefaults.standard.string(forKey: languageKey) == nil {
                    UserDefaults.standard.set(Self.language(option), forKey: languageKey)
                }
            }
            selected[key] = current(in: group)
        }
        observer = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.mediaSelectionDidChangeNotification, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.save() }
        }
    }

    func stop() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
    }

    /// The track chosen last time, or the closest to it. Without one in that language: subtitles in
    /// the language of the interface, and the title's own audio.
    static func preferred(_ characteristic: AVMediaCharacteristic, among options: [AVMediaSelectionOption],
                          titleLanguage: String? = nil) -> AVMediaSelectionOption? {
        guard let kind = kinds.first(where: { $0.characteristic == characteristic }) else { return nil }
        let saved = UserDefaults.standard.string(forKey: kind.languageKey)
        let usual = characteristic == .legible ? AppLanguage.locale.identifier : titleLanguage
        let descriptive: [AVMediaCharacteristic] =
            [.describesVideoForAccessibility, .describesMusicAndSoundForAccessibility]
        // Forced subtitles only translate signs.
        let options = options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
        let known = options.map { option in
            TrackOption(name: name(option), language: language(option),
                        isDescriptive: descriptive.contains(where: option.hasMediaCharacteristic))
        }
        return TrackChoice.index(in: known, name: UserDefaults.standard.string(forKey: kind.key),
                                 languages: [saved, usual].compactMap(\.self)).map { options[$0] }
    }

    private static func language(_ option: AVMediaSelectionOption) -> String? {
        option.extendedLanguageTag ?? option.locale?.identifier
    }

    private func current(in group: AVMediaSelectionGroup) -> String {
        item.currentMediaSelection.selectedMediaOption(in: group).map(Self.name) ?? Self.off
    }

    private static func name(_ option: AVMediaSelectionOption) -> String {
        option.displayName(with: Locale(identifier: "en"))
    }

    private func save() async {
        for (characteristic, key, languageKey) in Self.kinds {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: characteristic) else { continue }
            if characteristic == .legible, ignoresSubtitles { continue }
            let now = current(in: group)
            guard now != selected[key] else { continue }
            selected[key] = now
            UserDefaults.standard.set(now, forKey: key)
            if let option = item.currentMediaSelection.selectedMediaOption(in: group), let language = Self.language(option) {
                UserDefaults.standard.set(language, forKey: languageKey)
            }
        }
    }
}
