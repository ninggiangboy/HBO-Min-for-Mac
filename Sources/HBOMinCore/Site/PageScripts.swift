/// JavaScript the app runs in the site's own page.
public enum PageScripts {
    static var domainsJSON: String {
        "[" + Site.domains.map { "'\($0)'" }.joined(separator: ",") + "]"
    }

    /// The video the viewer is watching: the largest one on the page.
    private static let findVideo = """
    const v = [...document.querySelectorAll('video')]
      .sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0];
    """

    public static let togglePlay = "(() => { \(findVideo) if (v) v.paused ? v.play() : v.pause(); })()"

    public static func seek(by seconds: Int) -> String {
        "(() => { \(findVideo) if (v) v.currentTime += \(seconds); })()"
    }

    /// Moves a video that has started and is somewhere else. Returns true once there is nothing left to do.
    public static func resume(at seconds: Double) -> String {
        """
        (() => { \(findVideo)
          if (!v || v.paused || !(v.duration > \(seconds))) return false;
          if (Math.abs(v.currentTime - \(seconds)) > 30) v.currentTime = \(seconds);
          return true;
        })()
        """
    }

    public static let togglePictureInPicture = """
    (() => { \(findVideo)
      if (v && v.webkitSetPresentationMode)
        v.webkitSetPresentationMode(v.webkitPresentationMode === 'picture-in-picture' ? 'inline' : 'picture-in-picture');
    })()
    """

    /// Returns "width height droppedFrames totalFrames", or "" when nothing is loaded.
    public static let playbackStats = """
    (() => { \(findVideo)
      if (!v || !v.videoWidth) return '';
      const q = v.getVideoPlaybackQuality ? v.getVideoPlaybackQuality() : {};
      return [v.videoWidth, v.videoHeight, q.droppedVideoFrames || 0, q.totalVideoFrames || 0].join(' ');
    })()
    """

    /// The catalog page stays loaded behind the library; its trailers must not play there.
    public static let pauseOutsideWatch = """
    document.addEventListener('play', e => {
      if (!location.pathname.startsWith('/video/watch/')) e.target.pause();
    }, true)
    """

    public static let pauseAll = "document.querySelectorAll('video').forEach(v => v.pause())"

    /// Presses the site's own play button on a title page.
    public static let pressPlay = """
    (() => {
      if (location.pathname.startsWith('/video/watch/')) return true;
      const button = document.querySelector('[data-testid=play_button]');
      if (button) button.click();
      return !!button;
    })()
    """
}
