import AVFoundation
import SwiftUI

/// What the viewer can ask for with a key.
enum PlayerKey {
    case playPause, back, forward, up, down, accept, episodes, details, mute, subtitles, next
    /// Puts away an open list. Asked before `close`, and before leaving full screen.
    case dismiss
    case close
}

/// The picture, without any controls of its own.
struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    let pictureInPicture: PictureInPicture
    /// False once the film has been shrunk, while this is still sliding away.
    let isFront: Bool
    let onKey: (PlayerKey) -> Bool

    func makeNSView(context: Context) -> KeyedPlayerView {
        let view = KeyedPlayerView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: KeyedPlayerView, context: Context) {
        view.onKey = onKey
        view.isFront = isFront
        if isFront { pictureInPicture.show(player, in: view) }
    }
}

/// The picture where something else takes the keys: in the small bar, and in TV mode.
struct PlainSurface: NSViewRepresentable {
    let player: AVPlayer
    let pictureInPicture: PictureInPicture
    let isFront: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if isFront { pictureInPicture.show(player, in: view) }
    }
}

/// Holds the film and takes the keys a remote control would have. No title bar over the film.
final class KeyedPlayerView: NSView {
    var onKey: ((PlayerKey) -> Bool)?
    var isFront = true {
        didSet { if isFront != oldValue { showTitleBar(!isFront) } }
    }
    private var monitor: Any?

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        // Once shrunk, the title bar is back already, and the film may even have been opened again.
        if newWindow == nil, isFront { showTitleBar(true) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        showTitleBar(!isFront)
        // Buttons and sliders over the film take keys once clicked, so look at keys before they do.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, self.handle(event) else { return event }
            return nil
        }
    }

    private func showTitleBar(_ shown: Bool) {
        window?.toolbar?.isVisible = shown
        window?.titleVisibility = shown ? .visible : .hidden
        window?.titlebarAppearsTransparent = !shown
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard isFront, event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
        if event.keyCode == 53, onKey?(.dismiss) == true { return true }
        let fullScreen = window?.styleMask.contains(.fullScreen) == true
        // F, and Escape leaving full screen before it leaves the film.
        if event.keyCode == 3 || (event.keyCode == 53 && fullScreen) {
            window?.toggleFullScreen(nil)
            return true
        }
        let key: PlayerKey? = switch event.keyCode {
        case 49: .playPause
        case 123: .back
        case 124: .forward
        case 125: .down
        case 126: .up
        case 14: .episodes
        case 34: .details
        case 46: .mute
        case 8: .subtitles
        case 45: .next
        case 36, 76: .accept
        case 53: .close
        default: nil
        }
        // Holding one of these down must not keep switching.
        if event.isARepeat, key == .mute || key == .subtitles || key == .next { return true }
        return key.map { onKey?($0) == true } ?? false
    }
}
