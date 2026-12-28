import SwiftUI
import WebKit

/// The site itself, with a way back to the library under it.
struct SiteView: View {
    let site: SiteSession
    let floatOnTop: Bool
    let close: () -> Void

    var body: some View {
        WebViewHost(webView: site.webView, floatOnTop: floatOnTop)
            // A strip of its own, so it never covers the site's buttons.
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Button("Back to Library", systemImage: "chevron.left", action: close)
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
            if let status = site.errorMessage ?? site.stats?.summary {
                note(status)
            }
            if site.recorder.isRecording {
                note(String(localized: "Recording API: \(site.recorder.count) samples")).foregroundStyle(.orange)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout.monospacedDigit())
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassEffect()
    }
}

private struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView
    let floatOnTop: Bool

    func makeNSView(context: Context) -> WKWebView { webView }

    func updateNSView(_ view: WKWebView, context: Context) {
        // The window is attached after the first update.
        Task { @MainActor in
            view.window?.level = floatOnTop ? .floating : .normal
        }
    }
}
