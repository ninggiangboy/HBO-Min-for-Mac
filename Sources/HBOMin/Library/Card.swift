import HBOMinCore
import SwiftUI

struct Card: View {
    static let posterWidth: CGFloat = 170
    static let wideWidth: CGFloat = 290
    private static let shape = RoundedRectangle(cornerRadius: 12)

    let item: CatalogItem
    let selected: Bool

    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static func isWide(_ item: CatalogItem) -> Bool { item.kind == .video || item.kind == .page }
    static func width(of item: CatalogItem) -> CGFloat { isWide(item) ? wideWidth : posterWidth }

    private var width: CGFloat { Self.width(of: item) }
    private var raised: Bool { selected || hovered }

    var body: some View {
        let isWide = Self.isWide(item)
        VStack(alignment: .leading, spacing: 2) {
            Artwork(url: isWide ? item.landscape : item.poster ?? item.landscape,
                    width: width, ratio: isWide ? 16 / 9 : 2 / 3)
                .overlay(alignment: .bottom) { WatchedBar(progress: item.progress, width: width) }
                .clipShape(Self.shape)
                .overlay { Self.shape.strokeBorder(.primary.opacity(0.1)) }
                .overlay {
                    if selected { RoundedRectangle(cornerRadius: 15).stroke(.tint, lineWidth: 3).padding(-4) }
                }
                .shadow(color: .black.opacity(raised ? 0.35 : 0), radius: 12, y: 6)
                .scaleEffect(raised && !reduceMotion ? 1.03 : 1)
                .padding(.bottom, 6)
            Text(item.title).font(.body.weight(.medium)).lineLimit(1)
            if let subtitle = item.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(width: width, alignment: .leading)
        .contentShape(.rect)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.15), value: raised)
    }
}

/// How far a video has been watched, along the bottom of its picture.
struct WatchedBar: View {
    let progress: Double?
    let width: CGFloat
    var inset: CGFloat = 12
    var thickness: CGFloat = 4

    var body: some View {
        if let progress, progress < 1 {
            let length = width - 2 * inset
            Capsule().fill(.white.opacity(0.35))
                .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: max(length * progress, thickness)) }
                .frame(width: length, height: thickness)
                .padding(.vertical, inset)
                .frame(width: width)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
        }
    }
}

struct Artwork: View {
    let url: URL?
    let width: CGFloat
    let ratio: CGFloat

    var body: some View {
        AsyncImage(url: url.map { ArtworkURL.sized($0, pixels: Int(width * 2)) }) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .frame(width: width, height: width / ratio)
    }
}
