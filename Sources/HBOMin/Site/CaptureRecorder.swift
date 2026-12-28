import HBOMinCore
import SwiftUI
import WebKit

/// Writes down the structure of the site's own API calls while recording is on, never their values.
@MainActor @Observable
final class CaptureRecorder: NSObject, WKScriptMessageHandler {
    private(set) var isRecording = false
    /// Distinct samples written since recording started.
    private(set) var count = 0
    private var seen: Set<String> = []

    func setRecording(_ on: Bool) {
        isRecording = on
        if on { (seen, count) = ([], 0) }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard isRecording, Site.isStreamingHost(message.frameInfo.securityOrigin.host),
              let body = message.body as? [String: Any],
              let record = CaptureRedactor.record(from: body)
        else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(record),
              let line = String(data: data, encoding: .utf8),
              seen.insert(line).inserted
        else { return }
        AppLog.capture(line)
        count += 1
    }
}
