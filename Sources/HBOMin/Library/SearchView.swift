import HBOMinCore
import SwiftUI

struct SearchView: View {
    let isFront: Bool
    @State private var text = ""
    @State private var submitted = ""
    @FocusState private var focused: Bool
    /// Set when the arrow keys have moved from the search field into the results.
    @State private var browsing = false

    var body: some View {
        Group {
            if submitted.isEmpty {
                ContentUnavailableView("Find movies and series", systemImage: "magnifyingglass",
                                       description: Text("Type a title, then press the down arrow to choose."))
            } else {
                PageView(path: CatalogPath.search(submitted), grid: true,
                         isFront: isFront && browsing, back: { (browsing, focused) = (false, true) })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Results scroll away under the field.
        .safeAreaBar(edge: .top) { field }
        .onAppear { focused = true }
        .onChange(of: focused) { if focused { browsing = false } }
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { submitted = text.trimmingCharacters(in: .whitespaces) }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Movie or series title", text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onKeyPress(.downArrow) {
                    browsing = !submitted.isEmpty
                    return .handled
                }
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { (text, focused) = ("", true) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.title3)
        .padding(.horizontal, 16)
        .frame(height: 40)
        .glassEffect(.regular.interactive(), in: .capsule)
        .frame(maxWidth: 560)
        .padding(.horizontal, Shelf.margin)
        .padding(.vertical, 10)
    }
}
