import HBOMinCore
import MediaPlayer

/// Puts the film in Control Center and answers the media keys.
@MainActor
final class SystemControls {
    private struct State: Equatable {
        var title = "", subtitle = ""
        var isPaused = false, hasNext = false
        var speed = 1.0, duration = 0.0
        var skip = 10
    }

    private var targets: [(MPRemoteCommand, Any)] = []
    private var watcher: Task<Void, Never>?

    func start(_ playback: PlaybackController) {
        stop()
        let native = playback.native
        let commands = MPRemoteCommandCenter.shared()
        on(commands.togglePlayPauseCommand) { _ in native.togglePlay() }
        on(commands.playCommand) { _ in if native.isPaused { native.togglePlay() } }
        on(commands.pauseCommand) { _ in if !native.isPaused { native.togglePlay() } }
        on(commands.skipBackwardCommand) { _ in native.seek(by: -Double(SkipStep.seconds)) }
        on(commands.skipForwardCommand) { _ in native.seek(by: Double(SkipStep.seconds)) }
        on(commands.nextTrackCommand) { _ in playback.playNext() }
        on(commands.changePlaybackPositionCommand) { position in
            if let position { native.seek(to: position + (native.offer?.programmeStart ?? 0)) }
        }
        watcher = Task { [weak playback] in
            var shown: State?
            var expected = 0.0
            while !Task.isCancelled, let playback {
                let state = Self.state(of: playback)
                let elapsed = max(native.time - (native.offer?.programmeStart ?? 0), 0)
                // The system runs its own clock, so it only needs to hear about changes and jumps.
                if state != shown || abs(elapsed - expected) > 2 { Self.show(state, elapsed: elapsed) }
                shown = state
                expected = elapsed + (state.isPaused ? 0 : state.speed)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func stop() {
        watcher?.cancel()
        watcher = nil
        for (command, target) in targets { command.removeTarget(target) }
        targets = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    /// The system may call from any thread. `act` gets the position asked for, if there is one.
    private func on(_ command: MPRemoteCommand, _ act: @escaping @MainActor @Sendable (Double?) -> Void) {
        let target = command.addTarget { @Sendable event in
            let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime
            Task { @MainActor in act(position) }
            return .success
        }
        targets.append((command, target))
    }

    private static func state(of playback: PlaybackController) -> State {
        let native = playback.native
        return State(title: playback.nowPlaying?.title ?? "", subtitle: playback.nowPlaying?.subtitle ?? "",
                     isPaused: native.isPaused || native.isBuffering || playback.isRecovering || playback.isSwitching,
                     hasNext: playback.upNext != nil, speed: native.speed,
                     duration: max(native.duration - (native.offer?.programmeStart ?? 0), 0), skip: SkipStep.seconds)
    }

    private static func show(_ state: State, elapsed: Double) {
        let commands = MPRemoteCommandCenter.shared()
        commands.nextTrackCommand.isEnabled = state.hasNext
        commands.skipBackwardCommand.preferredIntervals = [NSNumber(value: state.skip)]
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: state.skip)]
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: state.title,
            MPMediaItemPropertyArtist: state.subtitle,
            MPMediaItemPropertyPlaybackDuration: state.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPaused ? 0 : state.speed,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: state.speed,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
        ]
        center.playbackState = state.isPaused ? .paused : .playing
    }
}
