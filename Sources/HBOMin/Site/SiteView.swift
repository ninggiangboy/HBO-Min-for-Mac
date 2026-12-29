import SwiftUI
import WebKit

/// The site itself, with a way back to the library under it.
struct SiteView: View {
    let site: SiteSession
    let close: () -> Void

    var body: some View {
        WebViewHost(webView: site.webView)
            // A strip of its own, so it never covers the site's buttons.
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Button("Back to Library", systemImage: "chevron.left", action: close)
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
            if let error = site.errorMessage {
                Text(error)
                    .font(.callout)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
    }
}

private struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView { webView }

    func updateNSView(_ view: WKWebView, context: Context) {}
}
