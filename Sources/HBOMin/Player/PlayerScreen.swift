import AVFoundation
import HBOMinCore
import SwiftUI
import UniformTypeIdentifiers

/// The film over the whole window, with controls that get out of its way and keyboard control.
struct PlayerScreen: View {
    @Bindable var playback: PlaybackController
    let video: AVPlayer
    /// Shrinks the film into the small bar over the library.
    let close: () -> Void
    let showDetails: () -> Void

    @State private var showsChrome = true
    @State private var pointerMoves = 0
    @State private var isOverBar = false
    @State private var isScrubbing = false
    @State private var panel: PlayerPanel?
    @State private var size = CGSize.zero
    @State private var countdown = Self.wait
    @State private var importFailed = false
    /// The item whose credits the viewer chose to watch.
    @State private var stayed: String?
    @AppStorage(Preference.autoplayNext) private var autoplayNext = true
    @AppStorage(Preference.syncProgress) private var syncProgress = true

    private static let wait = 10
    private var native: NativePlayer { playback.native }
    private var next: CatalogItem? {
        // The countdown waits while the viewer is choosing an episode.
        guard !playback.isMinimized, panel != .episodes, native.prompt == .upNext, stayed != playback.nowPlaying?.id else { return nil }
        return playback.upNext
    }
    /// True while the viewer is using the controls, so they must not disappear.
    private var holdsChrome: Bool { isOverBar || isScrubbing || panel != nil }
    /// Nil unless two subtitles share the picture.
    private var subtitlePair: (line: Double, bottom: Double)? {
        guard playback.isShowingTwoSubtitles else { return nil }
        return SubtitleLift.pair(width: size.width, height: size.height, pictureRatio: native.pictureRatio,
                                 barHeight: showsChrome ? PlayerBar.height + 8 : nil,
                                 scale: Double(native.subtitleSize) / 100)
    }
    private var subtitleLine: Double? {
        if let subtitlePair { return subtitlePair.line }
        guard showsChrome else { return nil }
        return SubtitleLift.linePercent(width: size.width, height: size.height,
                                        pictureRatio: native.pictureRatio, barHeight: PlayerBar.height)
    }
    /// Keeps the prompts above the bar when it is there, and low on the picture when it is not.
    private var promptBottom: Double { showsChrome ? PlayerBar.height + 8 : 36 }

    var body: some View {
        ZStack {
            Color.black
            PlayerSurface(player: video, pictureInPicture: playback.pictureInPicture,
                          isFront: !playback.isMinimized, onKey: handle)
            if let imported = playback.imported, imported.isShown, !playback.pictureInPicture.isActive {
                SubtitleOverlay(subtitles: imported, native: native, video: video, size: size,
                                barHeight: showsChrome ? PlayerBar.height + 8 : nil, bottom: subtitlePair?.bottom)
            }
            if playback.pictureInPicture.isActive {
                Label("Playing in Picture in Picture", systemImage: "pip.fill").font(.title3).foregroundStyle(.secondary)
            }
            // Click to pause, double click for full screen. The two clicks of a double click cancel out.
            Color.clear
                .contentShape(.rect)
                .gesture(TapGesture(count: 2).onEnded { NSApp.keyWindow?.toggleFullScreen(nil) })
                .simultaneousGesture(TapGesture().onEnded {
                    if panel == .episodes { withAnimation { panel = nil } } else { native.togglePlay() }
                    pointerMoves += 1
                })
            if playback.isWaiting {
                ProgressView().controlSize(.large).allowsHitTesting(false)
            }
        }
        .background(GeometryReader { proxy in
            Color.clear.onChange(of: proxy.size, initial: true) { _, new in size = new }
        })
        .overlay(alignment: .topLeading) { if showsChrome { header } }
        .overlay(alignment: .bottom) {
            if showsChrome {
                PlayerBar(playback: playback, panel: $panel, isScrubbing: $isScrubbing, importSubtitles: {
                    panel = nil
                    playback.isImportingSubtitles = true
                }, showDetails: showDetails)
                    .onHover { isOverBar = $0 }
                    .onDisappear { isOverBar = false }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Group {
                if let next { upNextButtons(next) } else if panel != .episodes { promptButton }
            }
            .padding(.trailing, 24)
            .padding(.bottom, promptBottom)
        }
        .overlay(alignment: .topTrailing) {
            if panel == .episodes {
                EpisodePanel(browser: playback.episodes, playing: playback.nowPlaying,
                             history: playback.history, choose: choose) {
                    withAnimation { panel = nil }
                }
                .padding(.top, 36)
                .padding(.trailing, 24)
                .padding(.bottom, PlayerBar.height + 8)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        // Not left to the panel, which outlives being closed for as long as it takes to slide away.
        .onChange(of: panel == .episodes ? playback.nowPlaying?.id : nil) { _, id in
            if id != nil, let playing = playback.nowPlaying { playback.episodes.open(around: playing) }
        }
        .task(id: autoplayNext ? next?.id : nil) {
            countdown = Self.wait
            guard autoplayNext, next != nil else { return }
            while countdown > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                // A pause also pauses the countdown; reaching the end does not.
                if native.isPlaying || native.isAtEnd { countdown -= 1 }
            }
            playback.playNext()
        }
        .fileImporter(isPresented: $playback.isImportingSubtitles,
                      allowedContentTypes: SubtitleFile.extensions.compactMap { UTType(filenameExtension: $0) }) { result in
            if case .success(let file) = result { importFailed = !playback.importSubtitles(from: file) }
        }
        // The file was meant for the film that was playing when the dialog opened.
        .onChange(of: playback.nowPlaying?.id) { playback.isImportingSubtitles = false }
        .alert("No subtitles could be read from this file.", isPresented: $importFailed) {} message: {
            Text("Choose an .srt or .vtt file.")
        }
        .onChange(of: subtitleLine, initial: true) { _, line in native.subtitleLift = line }
        .onDisappear { native.subtitleLift = nil }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onContinuousHover { phase in
            switch phase {
            case .active: pointerMoves += 1
            case .ended:
                // Controls appearing under a resting pointer end the hover too, so check it really left.
                let inside = NSApp.keyWindow?.frame.contains(NSEvent.mouseLocation) == true
                if !inside, !holdsChrome { withAnimation { showsChrome = false } }
            }
        }
        .task(id: [pointerMoves, holdsChrome ? 1 : 0]) {
            withAnimation { showsChrome = true }
            guard !holdsChrome else { return }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation { showsChrome = false }
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: close) {
                Image(systemName: "chevron.down").font(.title3.weight(.semibold)).frame(width: 24, height: 28)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Back to Library")
            .help("Back to Library")
            // The list of episodes needs its room in a small window.
            if !syncProgress, panel != .episodes {
                Text("Watch progress is saved on this Mac only (change in Settings)")
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        // Clear of the window's close and zoom buttons.
        .padding(.top, 36)
        .transition(.opacity)
    }

    @ViewBuilder private var promptButton: some View {
        if let (title, target) = skip {
            Button(title) { native.seek(to: target) }
                .buttonStyle(PromptStyle())
        }
    }

    /// Two small buttons, so the credits stay in view. The first fills as the countdown runs.
    private func upNextButtons(_ item: CatalogItem) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            Text([item.title, item.subtitle].compactMap(\.self).joined(separator: " · "))
                .font(.caption)
                .lineLimit(1)
                .frame(maxWidth: 280, alignment: .trailing)
                .shadow(color: .black, radius: 4)
            HStack(spacing: 8) {
                Button("Watch Credits") { stayed = playback.nowPlaying?.id }
                    .buttonStyle(PromptStyle())
                Button(autoplayNext ? "Next Episode (\(countdown))" : "Next Episode", systemImage: "play.fill") {
                    playback.playNext()
                }
                .buttonStyle(PromptStyle(filled: autoplayNext ? 1 - Double(countdown) / Double(Self.wait) : 0))
            }
        }
        .foregroundStyle(.white)
    }

    private var skip: (LocalizedStringKey, Double)? {
        switch native.prompt {
        case .enterProgramme(let target): ("Skip to Start", target)
        case .skip(.intro, let target): ("Skip Intro", target)
        case .skip(.recap, let target): ("Skip Recap", target)
        default: nil
        }
    }

    private func choose(_ episode: CatalogItem) {
        withAnimation { panel = nil }
        playback.switchTo(episode)
    }

    /// Keys that move around the open list of episodes instead of the film.
    private func handleInEpisodes(_ key: PlayerKey) -> Bool {
        let browser = playback.episodes
        switch key {
        case .up: browser.moveCursor(by: -1)
        case .down: browser.moveCursor(by: 1)
        case .back: browser.moveSeason(by: -1)
        case .forward: browser.moveSeason(by: 1)
        case .accept: browser.marked.map(choose)
        default: return false
        }
        return true
    }

    private func handle(_ key: PlayerKey) -> Bool {
        if panel == .episodes, handleInEpisodes(key) { return true }
        switch key {
        case .playPause: native.togglePlay()
        case .back: native.seek(by: -Double(SkipStep.seconds))
        case .forward: native.seek(by: Double(SkipStep.seconds))
        case .accept:
            if next != nil {
                playback.playNext()
            } else if let (_, target) = skip {
                native.seek(to: target)
            } else {
                return false
            }
        case .up: native.changeVolume(by: 0.05)
        case .down: native.changeVolume(by: -0.05)
        case .mute: native.isMuted.toggle()
        case .subtitles:
            guard playback.toggleSubtitles() else { return false }
        case .next:
            guard playback.upNext != nil else { return false }
            playback.playNext()
        case .episodes:
            guard playback.isSeries else { return false }
            withAnimation { panel = panel == .episodes ? nil : .episodes }
        case .details:
            guard playback.nowPlaying?.route != nil else { return false }
            showDetails()
        case .dismiss:
            guard panel != nil else { return false }
            withAnimation { panel = nil }
        case .close:
            close()
        }
        pointerMoves += 1
        return true
    }
}
