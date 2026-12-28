import AVFoundation
import SwiftUI

/// What the viewer can ask for with a key.
enum PlayerKey {
    case playPause, back, forward, accept, close
}

/// The picture, without any controls of its own.
struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    let pictureInPicture: PictureInPicture
    let onKey: (PlayerKey) -> Bool

    func makeNSView(context: Context) -> KeyedPlayerView {
        let view = KeyedPlayerView()
        view.playerLayer.player = player
        view.onKey = onKey
        view.pictureInPicture = pictureInPicture
        pictureInPicture.attach(view.playerLayer, in: view)
        return view
    }

    func updateNSView(_ view: KeyedPlayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
        view.onKey = onKey
    }

    static func dismantleNSView(_ view: KeyedPlayerView, coordinator: ()) {
        view.pictureInPicture?.detach(from: view)
        view.playerLayer.player = nil
    }
}

/// Draws the film in a layer of its own, which picture in picture needs, and takes the keys a remote
/// control would have. No title bar over the film.
final class KeyedPlayerView: NSView {
    let playerLayer = AVPlayerLayer()
    var onKey: ((PlayerKey) -> Bool)?
    weak var pictureInPicture: PictureInPicture?
    private var monitor: Any?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func makeBackingLayer() -> CALayer { playerLayer }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        if newWindow == nil { showTitleBar(true) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        showTitleBar(false)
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
        guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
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
        case 36, 76: .accept
        case 53: .close
        default: nil
        }
        return key.map { onKey?($0) == true } ?? false
    }
}
