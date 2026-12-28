import SwiftUI

/// A glass button for what the viewer can do right now.
struct PromptStyle: ButtonStyle {
    /// Share of the background already lit, for a countdown.
    var filled = 0.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(height: 40)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    Color.white.opacity(0.35).frame(width: proxy.size.width * filled)
                }
            }
            .clipShape(.capsule)
            .contentShape(.capsule)
            .glassEffect(.regular.interactive(), in: .capsule)
            .animation(.linear(duration: 1), value: filled)
    }
}
