import AVFoundation

/// The choices the viewer has for one kind of track.
struct TrackMenu: Identifiable {
    let id: String
    let title: String
    let group: AVMediaSelectionGroup
    let options: [AVMediaSelectionOption]
    var selected: AVMediaSelectionOption?

    var allowsNone: Bool { group.allowsEmptySelection && id == "subtitles" }

    @MainActor static func load(from item: AVPlayerItem) async -> [TrackMenu] {
        var menus: [TrackMenu] = []
        for (id, title, characteristic) in [("audio", String(localized: "Audio"), AVMediaCharacteristic.audible),
                                            ("subtitles", String(localized: "Subtitles"), .legible)] {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: characteristic) else { continue }
            // Forced subtitles only translate signs; the system adds them by itself.
            let options = group.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
            menus.append(TrackMenu(id: id, title: title, group: group, options: options,
                                   selected: item.currentMediaSelection.selectedMediaOption(in: group)))
        }
        return menus
    }
}
