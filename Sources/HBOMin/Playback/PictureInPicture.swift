import AVKit

/// Floats the film in the system's small window, over other apps.
@MainActor @Observable
final class PictureInPicture: NSObject {
    private(set) var isPossible = false
    private(set) var isActive = false

    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private weak var view: NSView?

    /// Follows the layer the film is drawn in. The view brings its window back afterwards.
    func attach(_ layer: AVPlayerLayer, in view: NSView) {
        guard let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.delegate = self
        (self.controller, self.view) = (controller, view)
        observation = controller.observe(\.isPictureInPicturePossible, options: .initial) { [weak self] _, _ in
            Task { @MainActor in self?.isPossible = self?.controller?.isPictureInPicturePossible ?? false }
        }
    }

    func detach(from view: NSView) {
        guard self.view === view else { return }
        controller?.stopPictureInPicture()
        observation = nil
        controller = nil
        (isPossible, isActive) = (false, false)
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
        view?.window?.makeKeyAndOrderFront(nil)
        completionHandler(true)
    }
}
