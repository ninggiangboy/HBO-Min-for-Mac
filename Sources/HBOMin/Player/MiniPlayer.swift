import AVFoundation
import HBOMinCore
import SwiftUI

/// The film and its main controls in a small floating bar, while the viewer browses the library.
struct MiniPlayer: View {
    /// With the margin under it.
    static let height = 78.0
    private static let line = Scrubber.Style(color: .primary, thickness: 3, activeThickness: 6, height: 10,
                                             labelY: -62, labelShade: 0.7)

    let playback: PlaybackController
    let video: AVPlayer
    let expand: () -> Void
    let close: () -> Void

    @State private var isScrubbing = false
    @AppStorage(Preference.autoplayNext) private var autoplayNext = true
    @AppStorage(Preference.skipSeconds) private var skipSeconds = 10

    private var native: NativePlayer { playback.native }

    var body: some View {
        HStack(spacing: 18) {
            controls
            film
            HStack(spacing: 2) {
                button("Open Player", "arrow.up.left.and.arrow.down.right", action: expand)
                button("Stop", "xmark", action: close)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 62)
        // Nothing behind the glass, or the page would no longer show through.
        .glassEffect(.regular, in: .capsule)
        .frame(maxWidth: 760)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        // There is no countdown here, so the next episode waits for the very end.
        .onChange(of: native.isAtEnd) { _, atEnd in
            if atEnd, autoplayNext, playback.isMinimized { playback.playNext() }
        }
    }

    /// The picture and title, over a thin timeline.
    private var film: some View {
        let start = native.offer?.programmeStart ?? 0
        return VStack(spacing: 0) {
            Button(action: expand) {
                HStack(spacing: 10) {
                    picture
                    VStack(alignment: .leading, spacing: 1) {
                        Text(playback.nowPlaying?.title ?? "").font(.body.weight(.semibold))
                        if let subtitle = playback.nowPlaying?.subtitle, !subtitle.isEmpty {
                            Text(subtitle).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Open Player")
            // What has loaded is left out: on a line this thin it hides how far the film has got.
            Scrubber(elapsed: max(native.time - start, 0), buffered: 0, length: max(native.duration - start, 0),
                     isScrubbing: $isScrubbing, style: Self.line) { native.seek(to: start + $0) }
        }
        .padding(.top, 6)
    }

    private var picture: some View {
        ZStack {
            Color.black
            PlainSurface(player: video, pictureInPicture: playback.pictureInPicture, isFront: playback.isMinimized)
            if playback.pictureInPicture.isActive {
                Color.black
                Image(systemName: "pip.fill").foregroundStyle(.white.opacity(0.7))
            }
            // Takes the click, which the film's own view would swallow.
            Color.clear.contentShape(.rect)
        }
        .frame(width: 75, height: 42)
        .clipShape(.rect(cornerRadius: 6))
    }

    private var controls: some View {
        let step = SkipStep.valid(skipSeconds)
        return HStack(spacing: 2) {
            button("Back \(step) Seconds", "gobackward.\(step)") { native.seek(by: -Double(step)) }
            if playback.isWaiting {
                ProgressView().controlSize(.small).frame(width: 34, height: 34)
            } else {
                button(native.isPaused ? "Play" : "Pause", native.isPaused ? "play.fill" : "pause.fill",
                       font: .title) { native.togglePlay() }
            }
            button("Forward \(step) Seconds", "goforward.\(step)") { native.seek(by: Double(step)) }
            if playback.upNext != nil {
                button("Next Episode", "forward.end.fill") { playback.playNext() }
            }
        }
    }

    private func button(_ name: LocalizedStringKey, _ icon: String, font: Font = .title3,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(font)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 34, height: 34)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .help(name)
    }
}
