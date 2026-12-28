import Testing
import WebKit
@testable import HBOMinCore

@MainActor
private final class Collector: NSObject, WKScriptMessageHandler {
    var messages: [[String: Any]] = []
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let body = message.body as? [String: Any] { messages.append(body) }
    }
}

/// Runs the hook in a real web view. The page is local; no request leaves the machine.
@MainActor
private func captured(from origin: String) async throws -> [[String: Any]] {
    let collector = Collector()
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.userContentController.add(collector, name: PageScripts.handlerName)
    configuration.userContentController.addUserScript(
        WKUserScript(source: PageScripts.captureHook, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    let webView = WKWebView(frame: .zero, configuration: configuration)
    webView.loadHTMLString("""
    <script>
    fetch('data:application/json,{"a":1}', {headers: {'x-test': '1'}}).then(r => r.json()).then(() => {
      const x = new XMLHttpRequest();
      x.open('GET', 'data:application/json,{"b":2}');
      x.onloadend = () => setTimeout(() => document.title = 'done', 200);
      x.send();
    });
    </script>
    """, baseURL: URL(string: origin))
    for _ in 0..<100 where webView.title != "done" {
        try await Task.sleep(for: .milliseconds(100))
    }
    #expect(webView.title == "done", "the hook must not break page requests")
    return collector.messages
}

@MainActor
@Test func hookReportsFetchAndXHROnStreamingPages() async throws {
    let messages = try await captured(from: "https://play.hbomax.com/")
    #expect(messages.compactMap { $0["responseBody"] as? String }.sorted() == [#"{"a":1}"#, #"{"b":2}"#])
    #expect(messages.first?["requestHeaders"] as? [String] == ["x-test"])
}

@MainActor
@Test func hookStaysInactiveElsewhere() async throws {
    #expect(try await captured(from: "https://example.org/").isEmpty)
}
