import HBOMinCore
import SwiftUI
import WebKit

/// The official site in a web view: it holds the sign-in, and it plays what the app cannot.
@MainActor @Observable
final class SiteSession: NSObject {
    let webView: WKWebView
    /// False while the native library covers the site.
    private(set) var isShowing = false
    private(set) var errorMessage: String?

    private var pressTask: Task<Void, Never>?

    override init() {
        let configuration = WKWebViewConfiguration()
        // The site rejects unknown browsers. This engine is Safari's WebKit.
        configuration.applicationNameForUserAgent = "Version/\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).0 Safari/605.1.15"
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        installScripts()
        load("/")
    }

    // MARK: Showing the site

    /// Shows the site itself: sign-in, profile picker, or a title's own page.
    func show(_ path: String = "/") {
        isShowing = true
        load(path)
    }

    /// Plays in the web player. Without a watch page, presses play on the title page.
    /// `time` is where the native player had got to. Its stream and the site's share one clock.
    func play(watch: String?, route: String?, at time: Double? = nil) {
        guard let path = watch ?? route else { return }
        pressTask?.cancel()
        show(path)
        pressTask = Task { [weak self] in
            if watch == nil { await self?.repeatUntilDone(PageScripts.pressPlay) }
            if let time { await self?.repeatUntilDone(PageScripts.resume(at: time)) }
        }
    }

    /// Runs a script every second until it returns true, for at most half a minute.
    private func repeatUntilDone(_ script: String) async {
        for _ in 0..<30 {
            try? await Task.sleep(for: .seconds(1))
            guard isShowing, !Task.isCancelled else { return }
            if (try? await webView.evaluateJavaScript(script) as? Bool) == true { return }
        }
    }

    /// Hides the site and puts it back on its home page, ready to serve the catalog.
    func close() {
        pressTask?.cancel()
        run(PageScripts.pauseAll)
        isShowing = false
        load("/")
    }

    func reload() {
        webView.reload()
    }

    private func load(_ path: String) {
        guard let url = URL(string: path, relativeTo: URL(string: Site.start)),
              url.scheme == "https", Site.isStreamingHost(url.host() ?? "")
        else { return }
        webView.load(URLRequest(url: url.absoluteURL))
    }

    // MARK: The site's own player

    func togglePlay() { run(PageScripts.togglePlay) }
    func seek(by seconds: Int) { run(PageScripts.seek(by: seconds)) }
    func togglePictureInPicture() { run(PageScripts.togglePictureInPicture) }

    private func run(_ script: String) {
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    // MARK: Scripts in the page

    private func installScripts() {
        let controller = webView.configuration.userContentController
        for source in [PageScripts.apiBridge, PageScripts.pauseOutsideWatch] {
            controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart,
                                                  forMainFrameOnly: false))
        }
    }
}

extension SiteSession: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorMessage = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Host only: paths and queries can carry sign-in tokens.
        AppLog.playback("loaded \(webView.url?.host() ?? "?")")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        errorMessage = error.localizedDescription
        AppLog.playback("load failed \((error as NSError).code)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // Sign-in pop-ups open in the same view.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.request.url?.scheme == "https" {
            webView.load(navigationAction.request)
        }
        return nil
    }
}
