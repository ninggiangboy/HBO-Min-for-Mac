import Testing
import WebKit
@testable import HBOMinCore

/// Stands in for the network: answers every request with a description of it.
private let echoingFetch = """
window.fetch = async (input, init) => String(input).endsWith('/headwaiter/v1/bootstrap') ? new Response(JSON.stringify({
  routing: { tenant: 'beam', homeMarket: 'apac', domain: 'svc.example' },
  apiGroups: { list: { baseUrl: 'https://default.{tenant}-{homeMarket}.{domain}' }, elsewhere: { baseUrl: 'https://default.other' } },
  endpoints: [{ path: '/my-list/show/away', apiGroup: 'elsewhere' }, { path: '/my-list', apiGroup: 'list' }],
})) : ({
  status: 200,
  text: async () => [(init && init.method) || 'GET', String(input), (init && init.headers && init.headers['x-session']) || '',
                     (init && init.body) || ''].join(' '),
});
"""

/// Runs the bridge in a real web view, after the page made the calls it learns the session from.
@MainActor
private func answer(_ script: String, _ arguments: [String: String]) async throws -> [String]? {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    for source in [echoingFetch, PageScripts.apiBridge] {
        configuration.userContentController.addUserScript(
            WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    }
    let webView = WKWebView(frame: .zero, configuration: configuration)
    webView.loadHTMLString("""
    <script>
    fetch('https://default.any-apac.svc.example/cms/x', { headers: { 'x-session': 'kept', 'x-device-info': 'web/1 (Mac; OS; id1/id2)' } });
    fetch('https://default.beam-apac.svc.example/users/me');
    fetch('https://default.any-any.svc.example/session-context/headwaiter/v1/bootstrap', { method: 'POST' });
    document.title = 'ready';
    </script>
    """, baseURL: URL(string: "https://play.hbomax.com/"))
    for _ in 0..<100 where webView.title != "ready" {
        try await Task.sleep(for: .milliseconds(50))
    }
    return try await webView.callAsyncJavaScript(script, arguments: arguments, contentWorld: .page) as? [String]
}

@MainActor
@Test func readsWithThePagesOwnSession() async throws {
    #expect(try await answer(PageScripts.callGet, ["path": "/cms/routes/home"])
        == ["200", "GET https://default.any-apac.svc.example/cms/routes/home kept "])
    #expect(try await answer(PageScripts.callGet, ["path": CatalogPath.account])
        == ["200", "GET https://default.beam-apac.svc.example/users/me kept "])
}

@MainActor
@Test func writesProgressButNothingUnlisted() async throws {
    #expect(try await answer(PageScripts.callPost, ["path": ProgressReport.path, "body": "b"])
        == ["200", "POST https://busy.any-apac.svc.example\(ProgressReport.path) kept b"])
    #expect(try await answer(PageScripts.callPost, ["path": "/users/me", "body": "b"]) == ["0", ""])
}

@MainActor
@Test func asksForPlaybackAsTheNamedDevice() async throws {
    let reply = try await answer(PageScripts.callPlayback, ["body": "{deviceId}", "client": "c", "device": "d {client}"])
    #expect(reply == ["200", "POST https://default.any-any.svc.example/any/playback/v1/playbackInfo kept id1"])
}

@MainActor
@Test func changesMyListOnTheHostTheSiteNames() async throws {
    #expect(try await answer(PageScripts.callPost, ["path": "/my-list/show/a-1", "body": ""])
        == ["200", "POST https://default.beam-apac.svc.example/my-list/show/a-1 kept "])
    #expect(try await answer(PageScripts.callDelete, ["path": "/my-list/show/a-1"])
        == ["200", "DELETE https://default.beam-apac.svc.example/my-list/show/a-1 kept "])
    // Nothing else can be deleted, and the session does not leave the service's own domain.
    for path in ["/my-list/show/a/b", ProgressReport.path, "/my-list/show/away"] {
        #expect(try await answer(PageScripts.callDelete, ["path": path]) == ["0", ""])
    }
}
