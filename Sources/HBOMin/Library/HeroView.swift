import HBOMinCore
import SwiftUI

/// The featured title, filling the page's width and running up under the toolbar.
struct HeroView: View {
    let item: CatalogItem
    let height: CGFloat
    let selected: Bool
    let primary: LocalizedStringKey
    let play: () -> Void
    let secondary: LocalizedStringKey
    /// Whether the title is in My List. Nil hides the button.
    var saved: Bool?
    var toggleSaved: () -> Void = {}
    let more: () -> Void
    /// Which of several featured titles this is, and how to jump to another.
    var position: (index: Int, count: Int, select: (Int) -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Color.black
            .overlay {
                AsyncImage(url: (item.landscape ?? item.poster).map { ArtworkURL.sized($0, pixels: 1280) }) { phase in
                    phase.image?.resizable().scaledToFill()
                }
                .id(item.id)
                .transition(.opacity)
            }
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.35),
                                       .init(color: .black.opacity(0.8), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            // Carries the picture on under the sidebar, where dark text would be lost on it.
            .backgroundExtensionEffect(isEnabled: colorScheme == .dark)
            .frame(height: height)
            .overlay(alignment: .bottomLeading) { details }
            .overlay(alignment: .bottom) { dots }
            .environment(\.colorScheme, .dark)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.title)
                .font(.system(size: 44, weight: .bold))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            if let subtitle = item.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.headline)
            }
            if let summary = item.summary {
                Text(summary).font(.title3).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
            }
            HStack(spacing: 12) {
                Button(action: play) {
                    Label(primary, systemImage: "play.fill")
                        .fontWeight(.semibold)
                        .foregroundStyle(.black)
                        .frame(minWidth: 110)
                }
                .buttonStyle(.glassProminent)
                .tint(.white)
                .overlay {
                    if selected { Capsule().stroke(.white, lineWidth: 3).padding(-5) }
                }
                if let saved {
                    Button(saved ? "In My List" : "Add to My List", systemImage: saved ? "checkmark" : "plus",
                           action: toggleSaved)
                        .contentTransition(.symbolEffect(.replace))
                        .buttonStyle(.glass)
                        .tint(.clear)
                        .help(saved ? "Remove from My List" : "Add to My List")
                }
                Button(secondary, action: more)
                    .buttonStyle(.glass)
                    .tint(.clear)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.extraLarge)
            .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: 560, alignment: .leading)
        .padding(.horizontal, Shelf.margin)
        .padding(.bottom, 44)
    }

    @ViewBuilder private var dots: some View {
        if let position, position.count > 1 {
            HStack(spacing: 0) {
                ForEach(0..<position.count, id: \.self) { index in
                    let current = index == position.index
                    Button { position.select(index) } label: {
                        Capsule().fill(.white.opacity(current ? 1 : 0.4))
                            .frame(width: current ? 18 : 7, height: 7)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 8)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Featured title \(index + 1)")
                    .accessibilityAddTraits(current ? .isSelected : [])
                }
            }
            .padding(.bottom, 10)
        }
    }
}
