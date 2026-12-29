import HBOMinCore
import SwiftUI

extension PlayerPrompt {
    /// What to call the jump on offer, and where it goes.
    var skip: (title: LocalizedStringKey, target: Double)? {
        switch self {
        case .enterProgramme(let target): ("Skip to Start", target)
        case .skip(.intro, let target): ("Skip Intro", target)
        case .skip(.recap, let target): ("Skip Recap", target)
        default: nil
        }
    }
}

/// Counts down to the next episode while it is on offer, then plays it.
struct NextEpisodeCountdown: ViewModifier {
    static let wait = 10

    /// The episode on offer, or nil while there is none or the viewer turned it down.
    let next: CatalogItem?
    let playback: PlaybackController
    @Binding var countdown: Int

    @AppStorage(Preference.autoplayNext) private var autoplayNext = true

    func body(content: Content) -> some View {
        content.task(id: autoplayNext ? next?.id : nil) {
            countdown = Self.wait
            guard autoplayNext, next != nil else { return }
            while countdown > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                // A pause also pauses the countdown; reaching the end does not.
                if playback.native.isPlaying || playback.native.isAtEnd { countdown -= 1 }
            }
            playback.playNext()
        }
    }
}
