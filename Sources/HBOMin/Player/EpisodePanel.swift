import HBOMinCore
import SwiftUI

/// The episodes of the series, down the side of the film.
struct EpisodePanel: View {
    static let width = 400.0

    let browser: EpisodeBrowser
    let playing: CatalogItem?
    let history: WatchHistory
    let choose: (CatalogItem) -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text("Episodes").font(.title3.bold())
                if let seasons = browser.seasons { seasonPicker(seasons) }
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 28, height: 28)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .help("Close")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .frame(width: Self.width)
        // Dark enough to read over a bright scene.
        .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
        .clipShape(.rect(cornerRadius: 20))
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    @ViewBuilder private func seasonPicker(_ seasons: SeasonPicker) -> some View {
        if seasons.options.count > 1 {
            // A plain picker takes the system's light look, which hides white text.
            Menu {
                Picker("Season", selection: Binding(get: { browser.season }, set: browser.choose)) {
                    ForEach(seasons.options) { Text($0.label).tag($0.id) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 6) {
                    Text(seasons.options.first { $0.id == browser.season }?.label ?? "")
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(.white.opacity(0.15), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Season")
            .accessibilityValue(seasons.options.first { $0.id == browser.season }?.label ?? "")
        } else if let only = seasons.options.first {
            Text(only.label).foregroundStyle(.white.opacity(0.7))
        }
    }

    @ViewBuilder private var content: some View {
        if browser.hasFailed {
            VStack(spacing: 12) {
                Text("The episodes could not be loaded.")
                Button("Try Again", action: browser.retry).buttonStyle(.glass)
            }
        } else if let items = browser.list?.items {
            if items.isEmpty { Text("Nothing Here").foregroundStyle(.white.opacity(0.7)) } else { rows(items) }
        } else {
            ProgressView()
        }
    }

    private func rows(_ items: [CatalogItem]) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(items) { item in
                        EpisodeRow(item: history.applied(to: item), isPlaying: item.videoID == playing?.videoID,
                                   isMarked: item.id == browser.marked?.id) { choose(item) }
                            .id(item.id)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
            .task(id: items.map(\.id)) {
                if let current = items.first(where: { $0.videoID == playing?.videoID }) {
                    scroll.scrollTo(current.id, anchor: .center)
                }
            }
            .onChange(of: browser.marked?.id) { _, marked in
                if let marked { withAnimation { scroll.scrollTo(marked) } }
            }
        }
    }
}

private struct EpisodeRow: View {
    private static let pictureWidth = 128.0

    let item: CatalogItem
    let isPlaying: Bool
    let isMarked: Bool
    let choose: () -> Void

    @State private var hovered = false

    private var title: String {
        item.episodeNumber.map { "\($0). \(item.title)" } ?? item.title
    }

    var body: some View {
        Button(action: choose) {
            HStack(alignment: .top, spacing: 12) {
                Artwork(url: item.landscape, width: Self.pictureWidth, ratio: 16 / 9)
                    .overlay(alignment: .bottom) { WatchedBar(progress: item.progress, width: Self.pictureWidth, inset: 8) }
                    .overlay {
                        if isPlaying {
                            Color.black.opacity(0.5)
                            Image(systemName: "waveform").font(.title2)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body.weight(isPlaying ? .bold : .medium)).lineLimit(2)
                    if isPlaying {
                        Text("Now Playing").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    } else if let summary = item.summary {
                        Text(summary).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(.white.opacity(isPlaying || hovered ? 0.12 : 0), in: .rect(cornerRadius: 12))
            .overlay {
                if isMarked { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 3) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(isPlaying ? .isSelected : [])
    }
}
