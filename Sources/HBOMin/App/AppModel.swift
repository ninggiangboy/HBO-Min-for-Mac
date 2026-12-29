import HBOMinCore
import SwiftUI

/// Builds the parts of the app, connects them, and holds where the viewer is.
/// The parts do not know each other; anything that involves two of them happens here.
@MainActor @Observable
final class AppModel {
    let site: SiteSession
    let catalog: CatalogClient
    let playback: PlaybackController

    private(set) var section = LibrarySection.home
    /// Catalog routes opened on top of the section.
    var path: [String] = []
    /// Changes when the library should reload, so watch progress stays current.
    private(set) var libraryVersion = 0

    /// The name of the profile in use, once the account has answered.
    private(set) var profileName: String?
    /// TV mode, while it is on.
    private(set) var tv: TVModel?

    /// What was put in or taken out of My List since the site was last open, by series or film.
    private var savedChanges: [String: Bool] = [:]

    /// True while the film or the site is over the library.
    var isLibraryCovered: Bool { site.isShowing || (playback.isActive && !playback.isMinimized) }

    init() {
        let site = SiteSession()
        let transport = PageTransport(webView: site.webView)
        let catalog = CatalogClient(transport: transport)
        self.site = site
        self.catalog = catalog
        playback = PlaybackController(catalog: catalog, streams: PlaybackClient(transport: transport),
                                      reports: ProgressClient(transport: transport)) { [weak site] item, time in
            site?.play(watch: item.watch, route: item.route, at: time)
        }
        if UserDefaults.standard.bool(forKey: Preference.tvMode) { tv = TVModel(app: self) }
    }

    // MARK: TV mode

    /// Swaps between the Mac interface and the one for a TV, on the page that is open.
    func setTVMode(_ on: Bool) {
        guard on != (tv != nil) else { return }
        UserDefaults.standard.set(on, forKey: Preference.tvMode)
        if on {
            tv = TVModel(app: self)
            // There is no small bar there.
            expandPlayer()
        } else {
            tv?.input.stop()
            tv = nil
        }
    }

    // MARK: Library

    /// Chooses a sidebar entry and starts it from its first page.
    func select(_ target: LibrarySection) {
        tv?.closeOverlays()
        section = target
        path = []
    }

    /// Goes to a sidebar entry from anywhere, shrinking the film or leaving the site.
    func go(to target: LibrarySection) {
        if site.isShowing { returnToLibrary() } else { minimizePlayer() }
        select(target)
    }

    /// Plays a video, or opens the page of anything else.
    func open(_ item: CatalogItem) {
        if item.kind == .video {
            playback.play(item)
        } else if let route = item.route {
            path.append(route)
        }
    }

    /// True when there is something to leave: the film, the site or an opened page.
    var canGoBack: Bool { isLibraryCovered || !path.isEmpty }

    func goBack() {
        if playback.isActive, !playback.isMinimized {
            minimizePlayer()
        } else if site.isShowing {
            returnToLibrary()
        } else {
            _ = path.popLast()
        }
    }

    func reload() {
        if site.isShowing { site.reload() } else { returnToLibrary() }
    }

    /// Reads who is watching, whose places in films are kept apart from the others'.
    func readProfile() async {
        guard let profile = await catalog.profile() else { return }
        profileName = profile.name
        playback.use(profile: profile)
    }

    /// Leaves the site and refreshes the library.
    func returnToLibrary() {
        site.close()
        // The list may have been changed there.
        savedChanges = [:]
        libraryVersion += 1
    }

    /// Nil when the item cannot be in My List.
    func isSaved(_ item: CatalogItem) -> Bool? {
        guard let id = item.showID, let saved = item.isSaved else { return nil }
        return savedChanges[id] ?? saved
    }

    /// Puts a title in My List or takes it out. Shows the change at once and takes it back when the
    /// service refuses it, which returns false.
    func toggleSaved(_ item: CatalogItem) async -> Bool {
        guard let id = item.showID, let saved = isSaved(item) else { return false }
        savedChanges[id] = !saved
        let accepted = await catalog.setSaved(!saved, showID: id)
        if accepted { libraryVersion += 1 } else { savedChanges[id] = saved }
        return accepted
    }

    /// Shows the site itself. The film stops: the site may play too, or change the profile.
    func openSite(_ path: String = "/") {
        guard playback.isActive else { return site.show(path) }
        guard let last = playback.close() else { return site.show(path) }
        var opened = false
        func open() {
            if !opened { site.show(path) }
            opened = true
        }
        // Leaving the page would cut off the last report, which is sent from it.
        Task { await last.value; open() }
        // A dead connection must not keep the site away.
        Task { try? await Task.sleep(for: .seconds(2)); open() }
    }

    /// Shrinks the film into the small bar and refreshes the library behind it. TV mode has no such
    /// bar, so there the film ends.
    func minimizePlayer() {
        if tv != nil {
            if playback.isActive { closePlayer() }
            return
        }
        withAnimation(.smooth(duration: 0.35)) { playback.minimize() }
        libraryVersion += 1
    }

    func expandPlayer() {
        withAnimation(.smooth(duration: 0.35)) { playback.expand() }
    }

    /// Leaves the native player and refreshes the library.
    func closePlayer() {
        let last = playback.close()
        // The library is read again only after the service has the final position.
        Task {
            await last?.value
            libraryVersion += 1
        }
    }

    /// Shrinks the film and opens the page of the film or series it is.
    func showDetails() {
        guard let route = playback.nowPlaying?.route else { return }
        minimizePlayer()
        if path.last != route { path.append(route) }
    }

    // MARK: Playback, in whichever player is in use

    func togglePlay() {
        if playback.isActive { playback.native.togglePlay() } else { site.togglePlay() }
    }

    func togglePictureInPicture() {
        if playback.isActive { playback.pictureInPicture.toggle() } else { site.togglePictureInPicture() }
    }

    func seek(by seconds: Int) {
        if playback.isActive { playback.native.seek(by: Double(seconds)) } else { site.seek(by: seconds) }
    }
}
