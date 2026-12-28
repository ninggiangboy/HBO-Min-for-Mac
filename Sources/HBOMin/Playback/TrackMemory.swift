import AVFoundation

/// Puts back the subtitle and audio tracks chosen last time, and remembers new choices.
@MainActor
final class TrackMemory {
    private static let off = "off"
    private static let kinds: [(characteristic: AVMediaCharacteristic, key: String)] =
        [(.legible, Preference.subtitleTrack), (.audible, Preference.audioTrack)]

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
        for (characteristic, key) in Self.kinds {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: characteristic) else { continue }
            let saved = UserDefaults.standard.string(forKey: key)
            if saved == Self.off {
                item.select(nil, in: group)
            } else if let option = group.options.first(where: { Self.name($0) == saved })
                        ?? fallback(characteristic, in: group) {
                item.select(option, in: group)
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

    /// Without a saved choice: Vietnamese subtitles, and the title's own audio.
    private func fallback(_ characteristic: AVMediaCharacteristic,
                          in group: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
        guard let language = characteristic == .legible ? "vi" : audioLanguage else { return nil }
        let plain = group.options.filter { !$0.hasMediaCharacteristic(.describesVideoForAccessibility) }
        return AVMediaSelectionGroup.mediaSelectionOptions(from: plain, filteredAndSortedAccordingToPreferredLanguages: [language]).first
    }

    private func current(in group: AVMediaSelectionGroup) -> String {
        item.currentMediaSelection.selectedMediaOption(in: group).map(Self.name) ?? Self.off
    }

    private static func name(_ option: AVMediaSelectionOption) -> String {
        option.displayName(with: Locale(identifier: "en"))
    }

    private func save() async {
        for (characteristic, key) in Self.kinds {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: characteristic) else { continue }
            if characteristic == .legible, ignoresSubtitles { continue }
            let now = current(in: group)
            guard now != selected[key] else { continue }
            selected[key] = now
            UserDefaults.standard.set(now, forKey: key)
        }
    }
}
