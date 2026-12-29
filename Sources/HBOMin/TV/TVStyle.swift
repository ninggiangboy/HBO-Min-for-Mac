import AppKit
import HBOMinCore
import SwiftUI

extension EnvironmentValues {
    /// Points on this screen for one point on a screen of 1920 by 1080, which TV mode is drawn for.
    @Entry var tvUnit: CGFloat = 1
}

/// Measures of TV mode, on a screen of 1920 by 1080.
enum TVSize {
    /// Clear of the edges, which some TVs cut off.
    static let margin: CGFloat = 120
    static let bottom: CGFloat = 60
    static let card: CGFloat = 340
    static let spacing: CGFloat = 40
    /// How much of the screen the rows take, under the details of what is chosen.
    static let rows: CGFloat = 500
    /// Heights of what a page is made of. They are fixed, so that where everything is can be told
    /// without drawing it.
    static let heading: CGFloat = 38, pills: CGFloat = 74, cards: CGFloat = 260
    /// Between the parts of one row, and between rows.
    static let gap: CGFloat = 22, rowGap: CGFloat = 34

    static func unit(for size: CGSize, percent: Int) -> CGFloat {
        max(min(size.width / 1920, size.height / 1080), 0.1) * CGFloat(percent) / 100
    }

    static func columns(width: CGFloat, unit: CGFloat) -> Int {
        max(1, Int((width - 2 * margin * unit + spacing * unit) / ((card + spacing) * unit)))
    }
}

/// Text measured in the units of TV mode.
private struct TVFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.tvUnit) private var unit

    func body(content: Content) -> some View { content.font(.system(size: size * unit, weight: weight)) }
}

extension View {
    func tvFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(TVFont(size: size, weight: weight))
    }
}

/// A button on a line of them. White while it is chosen, outlined while it is the one in use.
struct TVPill: View {
    let label: Text
    var icon: String?
    let isChosen: Bool
    var isCurrent = false
    let action: () -> Void

    @Environment(\.tvUnit) private var unit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12 * unit) {
                if let icon { Image(systemName: icon) }
                label.lineLimit(1)
            }
            .tvFont(28, .semibold)
            .foregroundStyle(isChosen ? .black : .white)
            .padding(.horizontal, 34 * unit)
            .frame(height: 66 * unit)
            .background(isChosen ? .white : .white.opacity(0.16), in: .capsule)
            .overlay { if isCurrent { RoundedRectangle(cornerRadius: 33 * unit, style: .circular).strokeBorder(.white.opacity(0.7), lineWidth: 3 * unit) } }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .scaleEffect(isChosen && !reduceMotion ? 1.06 : 1)
        .animation(.easeOut(duration: 0.15), value: isChosen)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

/// A picture with its name under it, which grows while it is chosen.
struct TVCard: View {
    let item: CatalogItem
    let isChosen: Bool
    var isPlaying = false
    let action: () -> Void

    @Environment(\.tvUnit) private var unit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A series also knows the number of the episode that playing it starts, which is not part of its name.
    private var name: String {
        guard item.kind == .video, let number = item.episodeNumber else { return item.title }
        return "\(number). \(item.title)"
    }

    var body: some View {
        let width = TVSize.card * unit
        let shape = RoundedRectangle(cornerRadius: 16 * unit)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14 * unit) {
                Artwork(url: item.landscape ?? item.poster, width: width, ratio: 16 / 9)
                    .overlay(alignment: .bottom) {
                        WatchedBar(progress: item.progress, width: width, inset: 16 * unit, thickness: 6 * unit)
                    }
                    .overlay {
                        if isPlaying {
                            Color.black.opacity(0.5)
                            Image(systemName: "waveform").tvFont(48)
                        }
                    }
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(.white.opacity(isChosen ? 1 : 0.12), lineWidth: (isChosen ? 5 : 1) * unit) }
                    .shadow(color: .black.opacity(isChosen ? 0.6 : 0), radius: 24 * unit, y: 14 * unit)
                    .scaleEffect(isChosen && !reduceMotion ? 1.08 : 1)
                Text(name)
                    .tvFont(24, .medium)
                    .foregroundStyle(.white.opacity(isChosen ? 1 : 0.65))
                    .lineLimit(1)
                    .offset(y: isChosen && !reduceMotion ? 6 * unit : 0)
            }
            .frame(width: width, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.18), value: isChosen)
        .accessibilityAddTraits(isPlaying ? .isSelected : [])
    }
}

/// A sideways line of pills, which can be of any width.
struct TVPills<Content: View>: View {
    let chosen: Int?
    /// Which to show when none of them is chosen.
    let resting: Int
    @ViewBuilder let content: Content

    @Environment(\.tvUnit) private var unit

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20 * unit) { content }
            }
            .contentMargins(.horizontal, TVSize.margin * unit, for: .scrollContent)
            .scrollClipDisabled()
            .onAppear { scroll.scrollTo(chosen ?? resting, anchor: .center) }
            // Not animated: a scroll asked for during the last one would be ignored.
            .onChange(of: chosen) { if let chosen { scroll.scrollTo(chosen, anchor: .center) } }
        }
        .frame(height: TVSize.pills * unit)
    }
}

/// A sideways line of cards, moved so that the chosen one comes first. It draws only the cards in
/// view, and changes course at once when a button is held down.
struct TVCards<Card: View>: View {
    let items: [CatalogItem]
    /// The first card in view, unless the line ends before the screen does.
    let first: Int
    /// How many fit beside each other.
    let columns: Int
    @ViewBuilder let card: (Int, CatalogItem) -> Card

    @Environment(\.tvUnit) private var unit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let step = (TVSize.card + TVSize.spacing) * unit
        let start = min(first, max(items.count - columns, 0))
        // A few more on either side, which pass by while it moves.
        let drawn = max(start - 3, 0)..<min(start + columns + 3, items.count)
        ZStack(alignment: .topLeading) {
            ForEach(drawn.map { ($0, items[$0]) }, id: \.1.id) { index, item in
                card(index, item).offset(x: CGFloat(index) * step)
            }
        }
        .offset(x: TVSize.margin * unit - CGFloat(start) * step)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: start)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: TVSize.cards * unit, alignment: .top)
    }
}

/// The picture of what is chosen, over the whole screen. It waits until the viewer stops moving, and
/// the last one stays until the next is there.
struct TVBackdrop: View {
    let url: URL?

    @State private var picture: NSImage?

    var body: some View {
        Color.black
            .overlay {
                if let picture {
                    Image(nsImage: picture).resizable().scaledToFill().id(picture).transition(.opacity)
                }
            }
            .clipped()
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.85), location: 0), .init(color: .black.opacity(0.1), location: 0.75)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black.opacity(0.9), location: 0.85)],
                               startPoint: .top, endPoint: .bottom)
            }
            .task(id: url) {
                guard let url else { return }
                if picture != nil { try? await Task.sleep(for: .milliseconds(250)) }
                guard !Task.isCancelled,
                      let (data, _) = try? await URLSession.shared.data(from: ArtworkURL.sized(url, pixels: 1280)),
                      !Task.isCancelled, let new = NSImage(data: data) else { return }
                withAnimation(.easeInOut(duration: 0.4)) { picture = new }
            }
            .accessibilityHidden(true)
    }
}

/// Which buttons do what right now, with the signs of the device used last.
struct TVHints: View {
    let input: TVInput
    let select: LocalizedStringKey?
    let back: LocalizedStringKey?

    @Environment(\.tvUnit) private var unit

    var body: some View {
        HStack(spacing: 32 * unit) {
            if let select { hint(input.pad?.buttonA.sfSymbolsName ?? (input.pad == nil ? "return" : "a.circle"), select) }
            if let back { hint(input.pad?.buttonB.sfSymbolsName ?? (input.pad == nil ? "escape" : "b.circle"), back) }
        }
        .tvFont(24, .medium)
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 26 * unit)
        .frame(height: 52 * unit)
        .background(.black.opacity(0.6), in: .capsule)
        .padding(.trailing, 60 * unit)
        .padding(.bottom, 32 * unit)
        .allowsHitTesting(false)
    }

    private func hint(_ symbol: String, _ name: LocalizedStringKey) -> some View {
        HStack(spacing: 10 * unit) {
            Image(systemName: symbol)
            Text(name)
        }
    }
}

/// Fills the screen while TV mode is on, and tells TV mode which window its keys come from.
struct TVWindow: NSViewRepresentable {
    let input: TVInput?

    func makeNSView(context: Context) -> TVWindowView { TVWindowView() }

    func updateNSView(_ view: TVWindowView, context: Context) { view.input = input }
}

final class TVWindowView: NSView {
    var input: TVInput? {
        didSet { if input !== oldValue { update() } }
    }
    /// True when it was TV mode that filled the screen, which it then also undoes.
    private var filledScreen = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        update()
    }

    private func update() {
        guard let window else { return }
        input?.window = window
        input?.start()
        // A window cannot change size while it is still being put on the screen.
        Task { @MainActor [weak self] in
            guard let self else { return }
            let isFull = window.styleMask.contains(.fullScreen)
            if self.input != nil, !isFull {
                self.filledScreen = true
                window.toggleFullScreen(nil)
            } else if self.input == nil, self.filledScreen {
                self.filledScreen = false
                if isFull { window.toggleFullScreen(nil) }
            }
        }
    }
}
