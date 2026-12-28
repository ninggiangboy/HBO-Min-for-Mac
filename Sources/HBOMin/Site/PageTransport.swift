import HBOMinCore
import WebKit

/// Makes the app's calls from inside the signed-in page, so the session never leaves it.
@MainActor
final class PageTransport: ServiceTransport {
    private let webView: WKWebView

    init(webView: WKWebView) {
        self.webView = webView
    }

    func get(_ path: String) async -> ServiceReply? {
        await call(PageScripts.callGet, ["path": path])
    }

    func post(_ path: String, body: String) async -> ServiceReply? {
        await call(PageScripts.callPost, ["path": path, "body": body])
    }

    func delete(_ path: String) async -> ServiceReply? {
        await call(PageScripts.callDelete, ["path": path])
    }

    func requestPlayback(body: String, client: String, device: String) async -> ServiceReply? {
        await call(PageScripts.callPlayback, ["body": body, "client": client, "device": device])
    }

    private func call(_ script: String, _ arguments: [String: String]) async -> ServiceReply? {
        let answer = try? await webView.callAsyncJavaScript(script, arguments: arguments,
                                                            contentWorld: .page) as? [String]
        guard let answer, answer.count == 2, let status = Int(answer[0]) else { return nil }
        return ServiceReply(status: status, body: Data(answer[1].utf8))
    }
}
