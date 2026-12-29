import AVFoundation
import HBOMinCore
import SwiftUI

/// Plays one protected HLS stream with AVPlayer. Keys stay inside the system's FairPlay stack.
@MainActor @Observable
final class NativePlayer {
    private(set) var player: AVPlayer?
    /// Seconds on the stream's clock, refreshed twice a second.
    private(set) var time = 0.0
    private(set) var offer: PlaybackOffer?
    /// True once playback is ready where it should start, with the viewer's tracks.
    private(set) var isSettled = false
    private(set) var duration = 0.0
    private(set) var bufferedEnd = 0.0
    private(set) var pictureRatio = 16.0 / 9
    private(set) var isPaused = false
    private(set) var isBuffering = false
    /// Audio and subtitle choices of the stream, filled once it is ready.
    private(set) var trackMenus: [TrackMenu] = []
    var isMuted = false {
        didSet { player?.isMuted = isMuted }
    }
    var volume = UserDefaults.standard.object(forKey: Preference.volume) as? Double ?? 1 {
        didSet {
            UserDefaults.standard.set(volume, forKey: Preference.volume)
            player?.volume = Float(volume)
        }
    }
    var speed = UserDefaults.standard.double(forKey: Preference.defaultSpeed) {
        didSet {
            player?.defaultRate = Float(speed)
            if player?.rate != 0 { player?.rate = Float(speed) }
        }
    }
    /// Line for the subtitles, in percent from the top of the picture, while controls cover them.
    var subtitleLift: Double? {
        didSet {
            if subtitleLift != oldValue, let item = player?.currentItem { applySubtitleStyle(to: item) }
        }
    }
    /// Percent of the system's caption size.
    var subtitleSize = UserDefaults.standard.object(forKey: Preference.subtitleSize) as? Int ?? 100 {
        didSet {
            UserDefaults.standard.set(subtitleSize, forKey: Preference.subtitleSize)
            if let item = player?.currentItem { applySubtitleStyle(to: item) }
        }
    }
    /// True while subtitles from a file are shown in place of the stream's own. The track chosen in
    /// `trackMenus` stays the same, and comes back afterwards.
    var hidesSubtitles = false {
        didSet {
            if hidesSubtitles != oldValue { applySubtitleHiding() }
        }
    }
    /// Called when the stream cannot be played, so the caller can fall back.
    var onFailure: (() -> Void)?

    private var keySession: AVContentKeySession?
    private var licence: LicenceDelegate?
    private var watcher: Task<Void, Never>?
    private var tracks: TrackMemory?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var breakObserver: (any NSObjectProtocol)?
    private var renewal: Task<Void, Never>?
    private var autoSkip = AutoSkip()
    /// True once the stream stopped short, which leaves the item looking ready.
    private var brokeOff = false

    static let speeds = [0.5, 0.75, 1, 1.25, 1.5]

    static let subtitleSizes: [(Int, String)] = [
        (80, String(localized: "Small")), (100, String(localized: "Medium")), (130, String(localized: "Large")),
        (170, String(localized: "Extra Large")),
    ]

    static func name(ofSpeed speed: Double) -> String {
        speed == 1 ? String(localized: "Normal") : "\(speed.formatted())×"
    }

    var isPlaying: Bool { player?.timeControlStatus == .playing }
    var isAtEnd: Bool { duration > 0 && time >= duration - 1 }
    var prompt: PlayerPrompt? { offer?.prompt(at: time) }
    var subtitleMenu: TrackMenu? { trackMenus.first { $0.id == "subtitles" } }
    /// The subtitles this viewer would most likely want when there are none on.
    var preferredSubtitle: AVMediaSelectionOption? {
        subtitleMenu.flatMap { TrackMemory.preferred(.legible, among: $0.options) }
    }

    /// `position` is in the programme, without what comes ahead of it in the stream.
    func play(_ offer: PlaybackOffer, resumeAt position: Double?, paused: Bool = false) {
        stop()
        let asset = AVURLAsset(url: offer.manifest)
        let delegate = LicenceDelegate(client: LicenceClient(offer: offer)) { outcome in
            Task { @MainActor in AppLog.playback("native key \(outcome)") }
        }
        let session = AVContentKeySession(keySystem: .fairPlayStreaming)
        session.setDelegate(delegate, queue: DispatchQueue(label: "hbomin.fairplay"))
        session.addContentKeyRecipient(asset)

        let item = AVPlayerItem(asset: asset)
        applySubtitleStyle(to: item)
        let player = AVPlayer(playerItem: item)
        player.isMuted = isMuted
        player.volume = Float(volume)
        player.defaultRate = Float(speed)
        (self.player, keySession, licence) = (player, session, delegate)
        autoSkip = AutoSkip()
        self.offer = offer
        // Start the clock where playback will start, so no prompt flashes for the bumpers.
        let start = position.map { $0 + offer.programmeStart }
        time = start ?? 0
        observe(player)
        renewKeys(of: session, by: offer.keysExpire)
        log("loading")
        // Asked for before anything loads, so a slow network fetches this part rather than the opening.
        if let start { seek(to: start) }
        if !paused { player.play() }
        let tracks = TrackMemory(item: item, player: player, audioLanguage: offer.audioLanguage)
        self.tracks = tracks
        watch(item, tracks: tracks)
    }

    /// Keeps the clock and the paused and buffering states current.
    private func observe(_ player: AVPlayer) {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 1000), queue: .main
        ) { [weak self] now in
            MainActor.assumeIsolated {
                if self?.player?.currentItem?.status == .readyToPlay { self?.tick(now.seconds) }
            }
        }
        statusObserver = player.observe(\.timeControlStatus) { [weak self] _, _ in
            Task { @MainActor in self?.readStatus() }
        }
        breakObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: player.currentItem, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.brokeOff = true }
        }
    }

    /// Asks for the keys again shortly before the time the service says they stop working.
    private func renewKeys(of session: AVContentKeySession, by expiry: Date?) {
        // A date days away tells when the title leaves the service, not when this viewing ends.
        guard let left = expiry?.timeIntervalSinceNow, left > 0, left < 86_400 else { return }
        log("keys expire in \(Int(left / 60)) min")
        renewal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(left - 300, left / 2)))
            if !Task.isCancelled { self?.licence?.renewKeys(of: session) }
        }
    }

    /// Follows the item until it fails or is replaced. Once it is ready, restores the viewer's
    /// tracks and marks playback as settled.
    private func watch(_ item: AVPlayerItem, tracks: TrackMemory) {
        watcher = Task { [weak self] in
            var last = ""
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let line: String
                switch self?.brokeOff == true ? .failed : item.status {
                case .failed:
                    guard !Task.isCancelled else { return }
                    let error = item.error as NSError?
                    let detail = await item.errorLog?.events.last?.errorStatusCode ?? 0
                    line = "failed \(error?.domain ?? "?") \(error?.code ?? 0) detail=\(detail)"
                    self?.log(line)
                    self?.onFailure?()
                    return
                case .readyToPlay:
                    await tracks.restore()
                    if self?.trackMenus.isEmpty == true {
                        let menus = await TrackMenu.load(from: item)
                        if !Task.isCancelled {
                            self?.trackMenus = menus
                            if self?.hidesSubtitles == true { self?.applySubtitleHiding() }
                        }
                    }
                    if !Task.isCancelled { self?.isSettled = true }
                    let size = item.presentationSize
                    let kbps = Int((await item.accessLog?.events.last?.indicatedBitrate ?? 0) / 1000)
                    line = "ready \(Int(size.width))×\(Int(size.height)) kbps=\(kbps)"
                default:
                    line = "loading"
                }
                if line != last { self?.log(line) }
                last = line
            }
        }
    }

    func togglePlay() {
        guard let player else { return }
        guard player.rate == 0 else { return player.pause() }
        if isAtEnd { seek(to: offer?.programmeStart ?? 0) }
        player.play()
    }

    func seek(by seconds: Double) {
        guard let player else { return }
        let target = player.currentTime() + CMTime(seconds: seconds, preferredTimescale: 1000)
        time = max(target.seconds, 0)
        player.seek(to: target)
    }

    func seek(to seconds: Double) {
        time = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 1000),
                     toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Turning it up or down also ends the muting.
    func changeVolume(by step: Double) {
        volume = min(max(((isMuted ? 0 : volume) + step) * 100, 0), 100).rounded() / 100
        isMuted = false
    }

    func select(_ option: AVMediaSelectionOption?, in menu: TrackMenu) {
        guard let item = player?.currentItem,
              let index = trackMenus.firstIndex(where: { $0.id == menu.id }) else { return }
        item.select(option, in: menu.group)
        trackMenus[index].selected = option
    }

    func stop() {
        watcher?.cancel()
        tracks?.stop()
        tracks = nil
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        timeObserver = nil
        statusObserver = nil
        breakObserver.map(NotificationCenter.default.removeObserver)
        breakObserver = nil
        renewal?.cancel()
        brokeOff = false
        isSettled = false
        (duration, bufferedEnd, isPaused, isBuffering, trackMenus) = (0, 0, false, false, [])
        keySession?.expire()
        (player, keySession, licence, offer) = (nil, nil, nil, nil)
    }

    private func tick(_ seconds: Double) {
        time = seconds
        guard let item = player?.currentItem else { return }
        if item.duration.seconds.isFinite { duration = item.duration.seconds }
        bufferedEnd = item.loadedTimeRanges.map { $0.timeRangeValue.end.seconds }.max() ?? 0
        let size = item.presentationSize
        if size.width > 0, size.height > 0 { pictureRatio = size.width / size.height }
        if isSettled, isPlaying, UserDefaults.standard.bool(forKey: Preference.autoSkip),
           let end = autoSkip.target(for: prompt) { seek(to: end) }
    }

    private func readStatus() {
        // A failed item stops the player. That is not the viewer pausing.
        guard let player, player.currentItem?.status != .failed, !brokeOff else { return }
        isPaused = player.timeControlStatus == .paused
        isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
    }

    private func applySubtitleStyle(to item: AVPlayerItem) {
        var attributes: [String: Any] = [kCMTextMarkupAttribute_RelativeFontSize as String: subtitleSize]
        if let subtitleLift {
            attributes[kCMTextMarkupAttribute_OrthogonalLinePositionPercentageRelativeToWritingDirection as String]
                = subtitleLift
        }
        let rule = AVTextStyleRule(textMarkupAttributes: attributes)
        item.textStyleRules = rule.map { [$0] }
    }

    /// Turning the track off is the only way that also clears the line on screen at once.
    private func applySubtitleHiding() {
        tracks?.ignoresSubtitles = hidesSubtitles
        guard let item = player?.currentItem,
              let menu = subtitleMenu else { return }
        item.select(hidesSubtitles ? nil : menu.selected, in: menu.group)
    }

    private func log(_ line: String) {
        AppLog.playback("native \(line)")
    }
}
