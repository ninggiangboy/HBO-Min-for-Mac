import HBOMinCore
import SwiftUI

/// The title and a floating glass bar with the timeline, over a soft shade.
struct PlayerBar: View {
    static let height = 140.0

    let playback: PlaybackController
    @Binding var panel: PlayerPanel?
    @Binding var isScrubbing: Bool
    let importSubtitles: () -> Void
    let showDetails: () -> Void

    @AppStorage(Preference.skipSeconds) private var skipSeconds = 10

    private var native: NativePlayer { playback.native }

    var body: some View {
        VStack(spacing: 22) {
            HStack(alignment: .bottom, spacing: 16) {
                title
                Spacer(minLength: 0)
                options
            }
            transport
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 22)
        .frame(height: Self.height, alignment: .bottom)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.height + 60)
                .allowsHitTesting(false)
        }
        .contentShape(.rect)
        .foregroundStyle(.white)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let subtitle = playback.nowPlaying?.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.7))
            }
            Text(playback.nowPlaying?.title ?? "").font(.title2.bold())
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.5), radius: 4)
    }

    private var options: some View {
        HStack(spacing: 2) {
            if playback.isSeries {
                button("Episodes", "rectangle.stack") { withAnimation { toggle(.episodes) } }
            }
            if playback.upNext != nil {
                button("Next Episode", "forward.end.fill") { playback.playNext() }
            }
            button("Audio and Subtitles", playback.isShowingSubtitles ? "captions.bubble.fill" : "captions.bubble") { toggle(.tracks) }
                .popover(isPresented: shows(.tracks), arrowEdge: .top) {
                    TrackPanel(playback: playback, importSubtitles: importSubtitles).preferredColorScheme(.dark)
                }
            button("Playback Speed", "gauge.with.dots.needle.67percent") { toggle(.speed) }
                .popover(isPresented: shows(.speed), arrowEdge: .top) { SpeedPanel(native: native).preferredColorScheme(.dark) }
            if playback.nowPlaying?.route != nil {
                button("Details", "info.circle", action: showDetails)
            }
            button("Picture in Picture", playback.pictureInPicture.isActive ? "pip.exit" : "pip.enter") {
                playback.pictureInPicture.toggle()
            }
            .disabled(!playback.pictureInPicture.isPossible)
            button("Full Screen", "arrow.up.left.and.arrow.down.right") {
                NSApp.keyWindow?.toggleFullScreen(nil)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 40)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var transport: some View {
        let start = native.offer?.programmeStart ?? 0
        let length = max(native.duration - start, 0)
        let elapsed = max(native.time - start, 0)
        let step = SkipStep.valid(skipSeconds)
        return HStack(spacing: 14) {
            HStack(spacing: 2) {
                button("Back \(step) Seconds", "gobackward.\(step)") { native.seek(by: -Double(step)) }
                button(native.isPaused ? "Play" : "Pause", native.isPaused ? "play.fill" : "pause.fill",
                       font: .title) { native.togglePlay() }
                button("Forward \(step) Seconds", "goforward.\(step)") { native.seek(by: Double(step)) }
            }
            Text(Timecode.string(elapsed)).accessibilityLabel("Time Watched")
            Scrubber(elapsed: elapsed, buffered: max(native.bufferedEnd - start, 0),
                     length: length, isScrubbing: $isScrubbing) { native.seek(to: start + $0) }
            Text("-" + Timecode.string(length - elapsed)).accessibilityLabel("Time Remaining")
            HStack(spacing: 2) {
                button(native.isMuted ? "Unmute" : "Mute", speakerIcon) { native.isMuted.toggle() }
                Slider(value: Binding(get: { native.isMuted ? 0 : native.volume },
                                      set: { (native.volume, native.isMuted) = ($0, false) }), in: 0...1)
                    .controlSize(.small)
                    .tint(.white)
                    .frame(width: 80)
                    .accessibilityLabel("Volume")
            }
        }
        .font(.callout.monospacedDigit())
        .padding(.leading, 8)
        .padding(.trailing, 18)
        .frame(height: 52)
        .glassEffect(.regular, in: .capsule)
    }

    private var speakerIcon: String {
        if native.isMuted || native.volume == 0 { return "speaker.slash.fill" }
        return native.volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"
    }

    private func toggle(_ target: PlayerPanel) {
        panel = panel == target ? nil : target
    }

    private func shows(_ target: PlayerPanel) -> Binding<Bool> {
        Binding(get: { panel == target }, set: { if !$0, panel == target { panel = nil } })
    }

    private func button(_ name: LocalizedStringKey, _ icon: String, font: Font = .title3,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(font)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .help(name)
    }
}
