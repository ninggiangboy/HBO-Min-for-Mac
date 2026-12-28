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

    /// What was put in or taken out of My List since the site was last open, by series or film.
    private var savedChanges: [String: Bool] = [:]

    /// True while the film or the site is over the library.
    var isLibraryCovered: Bool { site.isShowing || playback.isActive }

    init() {
        let site = SiteSession()
        let transport = PageTransport(webView: site.webView)
        let catalog = CatalogClient(transport: transport)
        self.site = site
        self.catalog = catalog
        playback = PlaybackController(catalog: catalog, streams: PlaybackClient(transport: transport),
                                      reports: ProgressClient(transport: transport)) { [weak site] item, route, time in
            site?.play(watch: item.watch, route: item.route ?? route, at: time)
        }
    }

    // MARK: Library

    /// Chooses a sidebar entry and starts it from its first page.
    func select(_ target: LibrarySection) {
        section = target
        path = []
    }

    /// Goes to a sidebar entry from anywhere, leaving the film or the site.
    func go(to target: LibrarySection) {
        closePlayer()
        if site.isShowing { returnToLibrary() }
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

    func goBack() {
        if playback.isActive {
            closePlayer()
        } else if site.isShowing {
            returnToLibrary()
        } else {
            _ = path.popLast()
        }
    }

    func reload() {
        if site.isShowing { site.reload() } else { returnToLibrary() }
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

    /// Leaves the native player and refreshes the library.
    func closePlayer() {
        let last = playback.close()
        // The library is read again only after the service has the final position.
        Task {
            await last?.value
            libraryVersion += 1
        }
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
