import AVKit

/// The layer the film is drawn in. There is one, moved to wherever the film is on show, so that
/// picture in picture carries on when the player is shrunk or opened.
final class FilmView: NSView {
    let playerLayer = AVPlayerLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { nil }

    override func makeBackingLayer() -> CALayer { playerLayer }

    func show(_ player: AVPlayer, in container: NSView) {
        if playerLayer.player !== player { playerLayer.player = player }
        guard superview !== container else { return }
        frame = container.bounds
        container.addSubview(self)
    }
}

/// Floats the film in the system's small window, over other apps.
@MainActor @Observable
final class PictureInPicture: NSObject {
    private(set) var isPossible = false
    private(set) var isActive = false

    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private let film = FilmView()

    /// Draws the film in this view, taking it from wherever it was drawn before.
    func show(_ player: AVPlayer, in container: NSView) {
        film.show(player, in: container)
        guard controller == nil, let controller = AVPictureInPictureController(playerLayer: film.playerLayer) else { return }
        controller.delegate = self
        self.controller = controller
        observation = controller.observe(\.isPictureInPicturePossible, options: .initial) { [weak self] _, _ in
            Task { @MainActor in self?.isPossible = self?.controller?.isPictureInPicturePossible ?? false }
        }
    }

    /// Call when the film is closed.
    func end() {
        controller?.stopPictureInPicture()
        observation = nil
        controller = nil
        (isPossible, isActive) = (false, false)
        film.playerLayer.player = nil
        film.removeFromSuperview()
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive { controller.stopPictureInPicture() } else { controller.startPictureInPicture() }
    }
}

extension PictureInPicture: @preconcurrency AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        isActive = true
        AppLog.playback("picture in picture on")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        isActive = false
        AppLog.playback("picture in picture off")
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: any Error) {
        isActive = false
        AppLog.playback("picture in picture failed \((error as NSError).domain) \((error as NSError).code)")
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler
                                    completionHandler: @escaping (Bool) -> Void) {
        NSApp.activate()
        film.window?.makeKeyAndOrderFront(nil)
        completionHandler(true)
    }
}
