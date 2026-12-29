import AVFoundation
import HBOMinCore
import SwiftUI

/// Decides what plays: finds the stream, falls back to the site, and knows what comes next.
@MainActor @Observable
final class PlaybackController {
    let native = NativePlayer()
    private(set) var nowPlaying: CatalogItem?
    private(set) var upNext: CatalogItem?
    /// True while a stream that broke off is being asked for again.
    private(set) var isRecovering = false
    /// True while another video has been asked for and the last one is still on screen.
    private(set) var isSwitching = false
    let episodes: EpisodeBrowser
    let pictureInPicture = PictureInPicture()
    /// Where titles were left on this Mac.
    let history = WatchHistory(file: AppFiles.folder.appending(path: "history.json"))
    /// Subtitles the viewer added to this title from a file.
    private(set) var imported: ImportedSubtitles? {
        didSet { updateSubtitleHiding() }
    }
    /// True when subtitles from a file are shown together with the title's own, not in their place.
    var showsBothSubtitles = UserDefaults.standard.bool(forKey: Preference.dualSubtitles) {
        didSet {
            UserDefaults.standard.set(showsBothSubtitles, forKey: Preference.dualSubtitles)
            updateSubtitleHiding()
        }
    }
    /// True while two subtitles are on the picture at once.
    var isShowingTwoSubtitles: Bool {
        imported?.isShown == true && showsBothSubtitles && native.subtitleMenu?.selected != nil
            && !pictureInPicture.isActive
    }
    var isShowingSubtitles: Bool {
        imported?.isShown == true || native.subtitleMenu?.selected != nil
    }
    /// Some titles do not let their own subtitles be turned off.
    var canTurnOffSubtitles: Bool { native.subtitleMenu?.allowsNone != false }
    /// True while the viewer is choosing a file of subtitles.
    var isImportingSubtitles = false
    /// What was on when the viewer last turned subtitles off with a key, to put the same back.
    private var turnedOff: (imported: Bool, track: AVMediaSelectionOption?)?
    /// True while the film plays in the small bar, with the library in view.
    private(set) var isMinimized = false
    /// True while there is nothing to see yet, or not any more.
    var isWaiting: Bool { !native.isSettled || native.isBuffering || isRecovering || isSwitching }
    /// True while the native player has a film, whether over the window or in the small bar.
    var isActive: Bool { native.player != nil }
    /// True when there are other episodes to choose from.
    var isSeries: Bool { nowPlaying?.videoType == "episode" && nowPlaying?.route != nil }

    private let catalog: CatalogClient
    private let streams: PlaybackClient
    private let reports: ProgressClient
    /// Plays an item on the site, given the time on the stream's clock if it had already been playing.
    private let playOnSite: (CatalogItem, Double?) -> Void
    private let systemControls = SystemControls()
    private let subtitleStore = SubtitleStore(folder: AppFiles.folder.appending(path: "Subtitles"))
    private var recovery = PlaybackRecovery()
    /// True when the stream being asked for should open over the window.
    private var opensFull = false
    private var task: Task<Void, Never>?
    private var progress: ProgressSync?

    init(catalog: CatalogClient, streams: PlaybackClient, reports: ProgressClient,
         playOnSite: @escaping (CatalogItem, Double?) -> Void) {
        episodes = EpisodeBrowser(catalog: catalog)
        (self.catalog, self.streams, self.reports, self.playOnSite) = (catalog, streams, reports, playOnSite)
    }

    /// Plays natively when the service offers a readable stream, else in the web player.
    /// `route` is the page it was started from, for an item that does not name its own.
    func play(_ item: CatalogItem, route: String? = nil) {
        // Starting over would lose the place of what is already playing in the small bar.
        if isActive, !isSwitching, let editID = item.editID, editID == nowPlaying?.editID {
            if native.isPaused { native.togglePlay() }
            return expand()
        }
        opensFull = true
        change(to: item, route: route)
    }

    /// Places are kept on this Mac for each profile apart.
    func use(profile: Profile) {
        do { try history.use(profile: profile.id) } catch {
            AppLog.playback("profile not saved, error \((error as NSError).code)")
        }
    }

    /// Shrinks the film into the small bar.
    func minimize() {
        opensFull = false
        if isActive { isMinimized = true }
    }

    func expand() { isMinimized = false }

    /// Plays another video where the last one was, over the window or in the small bar.
    private func change(to item: CatalogItem, route: String?) {
        var item = item
        item.route = item.route ?? route
        task?.cancel()
        // What was playing waits for the new stream, and may no longer ask for its own again.
        isSwitching = isActive
        native.onFailure = nil
        native.player?.pause()
        upNext = nil
        isRecovering = false
        recovery = PlaybackRecovery()
        guard let editID = item.editID else { return leaveToSite(item, at: nil) }
        task = Task { [weak self, item] in await self?.begin(item, editID: editID, again: false) }
    }

    /// Asks for a stream and plays it. `again` carries on from where the last one broke off.
    private func begin(_ item: CatalogItem, editID: String, again: Bool) async {
        let session = UUID().uuidString.lowercased()
        let offer = await offer(editID: editID, session: session)
        guard !Task.isCancelled else { return }
        let retry = { [weak self] in
            guard let self else { return }
            self.recover(item, editID: editID)
        }
        guard let offer else { return retry() }
        start(item, offer: offer, session: session, again: again, onFailure: retry)
        guard upNext == nil, let videoID = item.videoID else { return }
        let next = await catalog.video(after: videoID)
        if !Task.isCancelled { upNext = next }
    }

    /// Asks for the stream again after a break, or leaves it to the site when that does not help.
    private func recover(_ item: CatalogItem, editID: String) {
        let hadPlayed = native.isSettled && nowPlaying?.id == item.id
        guard let delay = recovery.delay(afterBreakAt: native.time, hadPlayed: hadPlayed) else {
            let played = isRecovering || hadPlayed
            return leaveToSite(item, at: played ? native.time : nil)
        }
        isRecovering = true
        AppLog.playback("native trying again")
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { await self?.begin(item, editID: editID, again: true) }
        }
    }

    private func leaveToSite(_ item: CatalogItem, at time: Double?) {
        _ = close()
        playOnSite(item, time)
    }

    func playNext() {
        if let upNext { change(to: upNext, route: nowPlaying?.route) }
    }

    /// Switches to another episode of the series that is playing.
    func switchTo(_ episode: CatalogItem) {
        if episode.videoID != nowPlaying?.videoID { change(to: episode, route: nowPlaying?.route) }
    }

    /// Records where the current playback stopped. Must run before the player is torn down.
    /// Returns the report still being sent, if any.
    @discardableResult
    func endProgress() -> Task<Void, Never>? {
        let last = progress?.finish()
        progress = nil
        return last
    }

    /// Stops native playback. Returns the report still being sent, if any.
    func close() -> Task<Void, Never>? {
        task?.cancel()
        let last = endProgress()
        native.stop()
        systemControls.stop()
        pictureInPicture.end()
        episodes.reset()
        (isMinimized, opensFull) = (false, false)
        isImportingSubtitles = false
        (nowPlaying, upNext, isRecovering, isSwitching, imported) = (nil, nil, false, false, nil)
        return last
    }

    /// Adds subtitles from a file to what is playing, in place of any added before. Returns false
    /// when the file has none that can be read.
    func importSubtitles(from file: URL) -> Bool {
        guard let data = try? Data(contentsOf: file),
              let subtitles = ImportedSubtitles(name: file.lastPathComponent, data: data) else { return false }
        imported = subtitles
        saveSubtitles()
        return true
    }

    /// True when the title's own subtitles in this language are on the picture.
    func isShowing(subtitle option: AVMediaSelectionOption) -> Bool {
        !native.hidesSubtitles && native.subtitleMenu?.selected == option
    }

    /// Shows the title's own subtitles, in place of those from a file unless both are wanted.
    func choose(subtitle option: AVMediaSelectionOption) {
        if !showsBothSubtitles { showImportedSubtitles(false) }
        if let menu = native.subtitleMenu { native.select(option, in: menu) }
    }

    /// Shows the subtitles from a file. When both are wanted, choosing them again hides them.
    func chooseImportedSubtitles() {
        showImportedSubtitles(!showsBothSubtitles || imported?.isShown != true)
    }

    func turnOffSubtitles() {
        showImportedSubtitles(false)
        if let menu = native.subtitleMenu { native.select(nil, in: menu) }
    }

    private func showImportedSubtitles(_ shown: Bool) {
        guard imported != nil, imported?.isShown != shown else { return }
        imported?.isShown = shown
        saveSubtitles()
    }

    /// Shows them this many seconds later than the file says.
    func setSubtitleDelay(_ seconds: Double) {
        imported?.delay = seconds
        saveSubtitles()
    }

    /// Turns off every subtitle, or puts back the ones there were. False when there are none.
    func toggleSubtitles() -> Bool {
        let menu = native.subtitleMenu
        let showsImported = imported?.isShown == true
        if isShowingSubtitles {
            // Some titles do not let their own subtitles be turned off.
            guard showsImported || menu?.allowsNone == true else { return false }
            turnedOff = (showsImported, menu?.selected)
            if let menu, menu.allowsNone { native.select(nil, in: menu) }
            showImportedSubtitles(false)
            return true
        }
        let before = turnedOff ?? (imported != nil, nil)
        turnedOff = nil
        let track = before.track ?? (before.imported && !showsBothSubtitles ? nil : native.preferredSubtitle)
        guard track != nil || (before.imported && imported != nil) else { return false }
        if let track, let menu { native.select(track, in: menu) }
        showImportedSubtitles(before.imported)
        return true
    }

    private func updateSubtitleHiding() {
        native.hidesSubtitles = imported?.isShown == true && !showsBothSubtitles
    }

    private func saveSubtitles() {
        guard let imported, let title = nowPlaying?.editID else { return }
        do {
            try subtitleStore.save(imported, for: title)
        } catch {
            AppLog.playback("imported subtitles not saved, error \((error as NSError).code)")
        }
    }

    private func start(_ item: CatalogItem, offer: PlaybackOffer, session: String, again: Bool,
                       onFailure: @escaping () -> Void) {
        // Ends the last playback first, so that its place is known if this is the same title.
        let last = again ? native.time : 0
        endProgress()
        let kept = history.applied(to: item)
        let saved = (kept.progress ?? 0) < 1 ? kept.position : nil
        // Read before the old stream is torn down. The viewer may have moved while it was broken.
        let position = again ? max(last - (native.offer?.programmeStart ?? 0), 0) : saved
        let paused = again && native.isPaused
        native.onFailure = onFailure
        if nowPlaying?.id != item.id {
            imported = item.editID.flatMap(subtitleStore.load)
            episodes.reset()
        }
        nowPlaying = item
        (isRecovering, isSwitching) = (false, false)
        if opensFull { isMinimized = false }
        opensFull = false
        turnedOff = nil
        native.play(offer, resumeAt: position, paused: paused)
        systemControls.start(self)
        progress = ProgressSync(native: native, item: item, offer: offer, session: session, client: reports,
                                history: history)
        progress?.start()
    }

    private func offer(editID: String, session: String) async -> PlaybackOffer? {
        do {
            return try await streams.offer(editID: editID, session: session)
        } catch {
            let status = (error as? NoStreamError)?.status.map(String.init)
            AppLog.playback("native no stream, status \(status ?? "none")")
            return nil
        }
    }
}
