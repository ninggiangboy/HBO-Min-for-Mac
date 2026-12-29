import AVFoundation
import HBOMinCore
import SwiftUI

/// What is over the film in TV mode, and what each command does there.
@MainActor @Observable
final class TVPlayer {
    enum Panel { case tracks, episodes, speed }
    enum Button { case playPause, tracks, episodes, next, speed }

    /// One line of things to choose from, over the film.
    struct Line {
        var focus: FocusLine
        var title: LocalizedStringKey?
        var names: [String] = []
        /// The ones in use now.
        var current: Set<Int> = []
        var choose: (Int) -> Void
    }

    static let timeline = "timeline", buttons = "buttons", episodeCards = "episodes"

    private(set) var isBarShown = false
    private(set) var panel: Panel?
    /// True for a moment after going back or forward, to show where that led.
    private(set) var isSeeking = false
    private(set) var place = FocusPlace()
    /// The item whose credits the viewer chose to watch.
    private var stayed: String?
    /// True from opening the list of episodes until the one playing has been found in it.
    private var looksForPlaying = false
    /// The item the bar was opened over, which does not carry over to the next.
    private var item: String?

    private let playback: PlaybackController
    private let close: () -> Void
    @ObservationIgnored private var hiding: Task<Void, Never>?

    init(playback: PlaybackController, close: @escaping () -> Void) {
        (self.playback, self.close) = (playback, close)
    }

    private var native: NativePlayer { playback.native }

    /// The episode on offer as the credits run.
    var next: CatalogItem? {
        guard panel != .episodes, native.prompt == .upNext, stayed != playback.nowPlaying?.id else { return nil }
        return playback.upNext
    }

    // MARK: What can be chosen

    var availableButtons: [Button] {
        [.playPause, .tracks] + (playback.isSeries ? [.episodes] : []) + (playback.upNext == nil ? [] : [.next]) + [.speed]
    }

    var lines: [Line] {
        switch panel {
        case nil:
            let available = availableButtons
            return [Line(focus: FocusLine(id: Self.timeline, count: 1)) { [native] _ in native.togglePlay() },
                    Line(focus: FocusLine(id: Self.buttons, count: available.count)) { [weak self] in self?.press(available[$0]) }]
        case .tracks: return trackLines
        case .speed:
            let speeds = NativePlayer.speeds
            return [Line(focus: FocusLine(id: "speeds", count: speeds.count), title: "Playback Speed",
                         names: speeds.map(NativePlayer.name(ofSpeed:)), current: Set(speeds.indices.filter { speeds[$0] == native.speed })) { [native] in
                native.speed = speeds[$0]
            }]
        case .episodes: return episodeLines
        }
    }

    private var trackLines: [Line] {
        var lines: [Line] = []
        if let audio = native.trackMenus.first(where: { $0.id == "audio" }) {
            lines.append(Line(focus: FocusLine(id: "audio", count: audio.options.count), title: "Audio",
                              names: audio.options.map { $0.displayName(with: AppLanguage.locale) },
                              current: Set(audio.options.indices.filter { audio.options[$0] == audio.selected })) { [native] in
                native.select(audio.options[$0], in: audio)
            })
        }
        var choices: [(name: String, isOn: Bool, choose: () -> Void)] = []
        if playback.canTurnOffSubtitles {
            choices.append((String(localized: "Off"), !playback.isShowingSubtitles, playback.turnOffSubtitles))
        }
        if let imported = playback.imported {
            choices.append((imported.name, imported.isShown, playback.chooseImportedSubtitles))
        }
        for option in native.subtitleMenu?.options ?? [] {
            choices.append((option.displayName(with: AppLanguage.locale), playback.isShowing(subtitle: option),
                            { [playback] in playback.choose(subtitle: option) }))
        }
        let all = choices
        lines.append(Line(focus: FocusLine(id: "subtitles", count: all.count), title: "Subtitles", names: all.map(\.name),
                          current: Set(all.indices.filter { all[$0].isOn })) { all[$0].choose() })
        return lines
    }

    private var episodeLines: [Line] {
        let browser = playback.episodes
        var lines: [Line] = []
        if let options = browser.seasons?.options, options.count > 1 {
            lines.append(Line(focus: FocusLine(id: "seasons", count: options.count), title: "Season", names: options.map(\.label),
                              current: Set(options.indices.filter { options[$0].id == browser.season })) { [weak self] in
                guard options[$0].id != browser.season else { return }
                self?.place.forget(Self.episodeCards)
                browser.choose(season: options[$0].id)
            })
        }
        if browser.hasFailed {
            lines.append(Line(focus: FocusLine(id: "retry", count: 1), title: "The episodes could not be loaded.",
                              names: [String(localized: "Try Again")]) { _ in browser.retry() })
        } else {
            let items = browser.list?.items
            lines.append(Line(focus: FocusLine(id: Self.episodeCards, count: items?.count)) { [weak self] in
                guard let self, let items else { return }
                self.leavePanel()
                self.isBarShown = false
                self.playback.switchTo(items[$0])
            })
        }
        return lines
    }

    /// The number of the thing chosen on a line, or nil while another line has it.
    func chosenColumn(on line: Line) -> Int? {
        let lines = lines.map(\.focus)
        guard isBarShown, let row = place.row(in: lines), lines[row].id == line.focus.id else { return nil }
        return place.column(in: lines[row])
    }

    /// Goes to the episode that is playing once the list of episodes is there.
    func findPlayingEpisode() {
        guard looksForPlaying, let items = playback.episodes.list?.items,
              let line = lines.first(where: { $0.focus.id == Self.episodeCards }) else { return }
        looksForPlaying = false
        guard let playing = items.firstIndex(where: { $0.videoID == playback.nowPlaying?.videoID }) else { return }
        place.choose(line.focus, column: playing, in: lines.map(\.focus))
    }

    // MARK: Commands

    func handle(_ command: RemoteCommand) {
        if item != playback.nowPlaying?.id {
            item = playback.nowPlaying?.id
            (isBarShown, panel, place) = (false, nil, FocusPlace())
        }
        switch command {
        case .playPause: native.togglePlay()
        case .rewind: seek(-1)
        case .forward: seek(1)
        case .volumeUp: native.changeVolume(by: 0.05)
        case .volumeDown: native.changeVolume(by: -0.05)
        case .menu: if isBarShown { hideBar() } else { showBar() }
        default: if isBarShown { handleInBar(command) } else { handleOverFilm(command) }
        }
        hideLater()
    }

    private func handleOverFilm(_ command: RemoteCommand) {
        switch command {
        case .up, .down: showBar()
        case .left: seek(-1)
        case .right: seek(1)
        case .select:
            if next != nil {
                playback.playNext()
            } else if let (_, target) = native.prompt?.skip {
                native.seek(to: target)
            } else {
                native.togglePlay()
            }
        case .back: if next != nil { stayed = playback.nowPlaying?.id } else { close() }
        default: break
        }
    }

    private func handleInBar(_ command: RemoteCommand) {
        let lines = lines
        let focus = lines.map(\.focus)
        guard let row = place.row(in: focus) else {
            if command == .back { leavePanel() }
            return
        }
        let isOnTimeline = focus[row].id == Self.timeline
        switch command {
        case .back: if panel != nil { leavePanel() } else { hideBar() }
        case .select: choose(lines[row], place.column(in: focus[row]))
        case .left: if isOnTimeline { seek(-1) } else { _ = place.move(.left, in: focus) }
        case .right: if isOnTimeline { seek(1) } else { _ = place.move(.right, in: focus) }
        case .down: _ = place.move(.down, in: focus)
        // Up from the top of the bar puts it away again.
        case .up: if !place.move(.up, in: focus), panel == nil { hideBar() }
        default: break
        }
    }

    /// Chooses something on a line, as a click on it also does.
    func choose(_ line: Line, _ column: Int) {
        guard column < line.focus.count ?? 0 else { return }
        place.choose(line.focus, column: column, in: lines.map(\.focus))
        line.choose(column)
    }

    private func press(_ button: Button) {
        switch button {
        case .playPause: native.togglePlay()
        case .next: playback.playNext()
        case .tracks: open(.tracks)
        case .speed: open(.speed)
        case .episodes:
            looksForPlaying = true
            if let playing = playback.nowPlaying { playback.episodes.open(around: playing) }
            open(.episodes)
            findPlayingEpisode()
        }
    }

    /// Opens a list on what is in use, so that pressing once too often changes nothing.
    private func open(_ panel: Panel) {
        self.panel = panel
        let lines = lines
        for line in lines {
            if let current = line.current.min() { place.choose(line.focus, column: current, in: lines.map(\.focus)) }
        }
    }

    private func leavePanel() {
        (panel, looksForPlaying) = (nil, false)
        // Back on the button that opened it, whose place on its line is remembered.
        let lines = lines.map(\.focus)
        if let line = lines.last { place.choose(line, column: place.column(in: line), in: lines) }
    }

    private func showBar() {
        isBarShown = true
        let lines = lines.map(\.focus)
        if let line = lines.last { place.choose(line, column: 0, in: lines) }
    }

    private func hideBar() { (isBarShown, panel) = (false, nil) }

    private func seek(_ direction: Double) {
        native.seek(by: direction * Double(SkipStep.seconds))
        isSeeking = true
    }

    /// Puts things away once the viewer has left them alone, unless a list is open or the film waits.
    private func hideLater() {
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.isSeeking = false
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, let self, self.panel == nil, !self.native.isPaused else { return }
            self.isBarShown = false
        }
    }
}
