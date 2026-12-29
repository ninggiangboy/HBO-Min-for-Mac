import AVFoundation
import HBOMinCore
import SwiftUI

/// The film in TV mode, with controls that are chosen rather than pointed at.
struct TVPlayerView: View {
    let playback: PlaybackController
    let video: AVPlayer
    let player: TVPlayer
    let input: TVInput
    let percent: Int

    @State private var size = CGSize.zero
    @State private var countdown = NextEpisodeCountdown.wait
    @AppStorage(Preference.autoplayNext) private var autoplayNext = true

    private var native: NativePlayer { playback.native }
    private var unit: CGFloat { TVSize.unit(for: size, percent: percent) }
    private var showsBar: Bool { player.isBarShown || player.isSeeking }
    /// Height of what covers the bottom of the picture, or nil while nothing does.
    private var barHeight: Double? {
        guard showsBar else { return nil }
        return (player.panel == .episodes ? 560 : player.panel == .tracks ? 470 : player.isBarShown ? 330 : 230) * unit
    }
    private var subtitlePair: (line: Double, bottom: Double)? {
        guard playback.isShowingTwoSubtitles else { return nil }
        return SubtitleLift.pair(width: size.width, height: size.height, pictureRatio: native.pictureRatio,
                                 barHeight: barHeight, scale: Double(native.subtitleSize) / 100)
    }
    private var subtitleLine: Double? {
        subtitlePair?.line ?? barHeight.flatMap {
            SubtitleLift.linePercent(width: size.width, height: size.height, pictureRatio: native.pictureRatio, barHeight: $0)
        }
    }

    var body: some View {
        ZStack {
            Color.black
            PlainSurface(player: video, pictureInPicture: playback.pictureInPicture, isFront: !playback.isMinimized)
            if let imported = playback.imported, imported.isShown, !playback.pictureInPicture.isActive {
                SubtitleOverlay(subtitles: imported, native: native, video: video, size: size,
                                barHeight: barHeight, bottom: subtitlePair?.bottom)
            }
            if playback.pictureInPicture.isActive {
                Label("Playing in Picture in Picture", systemImage: "pip.fill").tvFont(34).foregroundStyle(.secondary)
            }
            if playback.isWaiting {
                ProgressView().controlSize(.extraLarge)
            } else if native.isPaused {
                Image(systemName: "pause.fill").tvFont(120).shadow(radius: 20)
            }
        }
        .contentShape(.rect)
        .onTapGesture { player.handle(.select) }
        .overlay(alignment: .bottom) { if showsBar { bar.transition(.opacity) } }
        .overlay(alignment: .bottomTrailing) { prompt }
        .animation(.easeOut(duration: 0.2), value: showsBar)
        .animation(.easeOut(duration: 0.2), value: player.panel)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onChange(of: subtitleLine, initial: true) { _, line in native.subtitleLift = line }
        .onDisappear { native.subtitleLift = nil }
        .onChange(of: playback.episodes.list) { player.findPlayingEpisode() }
        .modifier(NextEpisodeCountdown(next: player.next, playback: playback, countdown: $countdown))
        .environment(\.tvUnit, unit)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .ignoresSafeArea()
    }

    // MARK: What the film offers

    /// Out of the way of the bar, where the same things can be chosen.
    @ViewBuilder private var prompt: some View {
        if !player.isBarShown {
            if let next = player.next {
                VStack(alignment: .trailing, spacing: 16 * unit) {
                    Text([next.title, next.subtitle].compactMap(\.self).joined(separator: " · "))
                        .tvFont(26).lineLimit(1).shadow(color: .black, radius: 4)
                        .padding(.trailing, 60 * unit)
                    TVHints(input: input, select: autoplayNext ? "Next Episode (\(countdown))" : "Next Episode", back: "Watch Credits")
                }
                .padding(.bottom, player.isSeeking ? 200 * unit : 0)
            } else if let skip = native.prompt?.skip {
                TVHints(input: input, select: skip.title, back: nil)
                    .padding(.bottom, player.isSeeking ? 200 * unit : 0)
            }
        }
    }

    // MARK: Bar

    private var bar: some View {
        VStack(alignment: .leading, spacing: 26 * unit) {
            VStack(alignment: .leading, spacing: 6 * unit) {
                if let subtitle = playback.nowPlaying?.subtitle, !subtitle.isEmpty {
                    Text(subtitle).tvFont(26, .medium).foregroundStyle(.white.opacity(0.7))
                }
                Text(playback.nowPlaying?.title ?? "").tvFont(42, .bold)
            }
            .lineLimit(1)
            .padding(.horizontal, TVSize.margin * unit)
            if player.panel == nil || !player.isBarShown { timeline.padding(.horizontal, TVSize.margin * unit) }
            if player.isBarShown {
                ForEach(player.lines, id: \.focus.id) { line in
                    switch line.focus.id {
                    case TVPlayer.timeline: EmptyView()
                    case TVPlayer.buttons: HStack(spacing: 20 * unit) { buttons(line) }.padding(.horizontal, TVSize.margin * unit)
                    case TVPlayer.episodeCards: episodes(line)
                    default: choices(line)
                    }
                }
            }
        }
        .padding(.top, 160 * unit)
        .padding(.bottom, TVSize.bottom * unit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.85), location: 0.45)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private var timeline: some View {
        let start = native.offer?.programmeStart ?? 0
        let length = max(native.duration - start, 0)
        let elapsed = max(native.time - start, 0)
        let isChosen = player.isBarShown && player.lines.first.flatMap(player.chosenColumn) != nil
        let height = (isChosen ? 16 : 8) * unit
        return VStack(spacing: 14 * unit) {
            GeometryReader { proxy in
                let played = proxy.size.width * (length > 0 ? min(elapsed / length, 1) : 0)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25)).frame(height: height)
                    Capsule().fill(.white).frame(width: max(played, height), height: height)
                    if isChosen {
                        Circle().fill(.white).frame(width: 34 * unit, height: 34 * unit).offset(x: played - 17 * unit)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 34 * unit)
            HStack {
                Text(Timecode.string(elapsed)).accessibilityLabel("Time Watched")
                Spacer()
                Text("-" + Timecode.string(length - elapsed)).accessibilityLabel("Time Remaining")
            }
            .tvFont(26, .medium)
            .monospacedDigit()
        }
        .animation(.easeOut(duration: 0.15), value: isChosen)
    }

    private func buttons(_ line: TVPlayer.Line) -> some View {
        ForEach(Array(player.availableButtons.enumerated()), id: \.element) { index, button in
            let (name, icon): (LocalizedStringKey, String) = switch button {
            case .playPause: native.isPaused ? ("Play", "play.fill") : ("Pause", "pause.fill")
            case .tracks: ("Audio and Subtitles", "captions.bubble")
            case .episodes: ("Episodes", "rectangle.stack")
            case .next: ("Next Episode", "forward.end.fill")
            case .speed: ("Playback Speed", "gauge.with.dots.needle.67percent")
            }
            TVPill(label: Text(name), icon: icon, isChosen: player.chosenColumn(on: line) == index) { player.choose(line, index) }
        }
    }

    private func choices(_ line: TVPlayer.Line) -> some View {
        VStack(alignment: .leading, spacing: 14 * unit) {
            if let title = line.title {
                Text(title).tvFont(26, .semibold).foregroundStyle(.white.opacity(0.7)).padding(.leading, TVSize.margin * unit)
            }
            TVPills(chosen: player.chosenColumn(on: line), resting: line.current.min() ?? 0) {
                ForEach(line.names.indices, id: \.self) { index in
                    TVPill(label: Text(line.names[index]), isChosen: player.chosenColumn(on: line) == index,
                           isCurrent: line.current.contains(index)) { player.choose(line, index) }
                        .id(index)
                }
            }
        }
    }

    @ViewBuilder private func episodes(_ line: TVPlayer.Line) -> some View {
        if playback.episodes.list?.items.isEmpty == true {
            Text("Nothing Here").tvFont(28).opacity(0.7).padding(.leading, TVSize.margin * unit)
                .frame(height: TVSize.cards * unit)
        } else if let items = playback.episodes.list?.items {
            let column = player.chosenColumn(on: line)
            TVCards(items: items, first: player.place.column(in: line.focus), columns: TVSize.columns(width: size.width, unit: unit)) { index, item in
                TVCard(item: playback.history.applied(to: item), isChosen: column == index,
                       isPlaying: item.videoID == playback.nowPlaying?.videoID) { player.choose(line, index) }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: TVSize.cards * unit)
        }
    }
}
