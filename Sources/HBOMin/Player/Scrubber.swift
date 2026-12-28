import HBOMinCore
import SwiftUI

/// A bar that thickens under the pointer, showing the time it points at.
struct Scrubber: View {
    /// How it looks where it is.
    struct Style {
        var color = Color.white
        var thickness = 6.0, activeThickness = 10.0, height = 20.0
        /// Where the time under the pointer is, and how dark the shape behind it is.
        var labelY = -26.0, labelShade = 0.0
    }

    let elapsed, buffered, length: Double
    @Binding var isScrubbing: Bool
    var style = Style()
    let seek: (Double) -> Void

    @State private var hover: Double?
    @State private var drag: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let played = drag ?? fraction(elapsed)
            let active = drag != nil || hover != nil
            let thickness = active ? style.activeThickness : style.thickness
            ZStack(alignment: .leading) {
                Rectangle().fill(style.color.opacity(0.2)).frame(height: thickness)
                Rectangle().fill(style.color.opacity(0.2)).frame(width: width * fraction(buffered), height: thickness)
                Rectangle().fill(style.color).frame(width: width * played, height: thickness)
            }
            .clipShape(.capsule)
            .animation(.easeOut(duration: 0.15), value: active)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .overlay(alignment: .topLeading) {
                if let point = drag ?? hover {
                    Text(Timecode.string(point * length))
                        .font(.callout.monospacedDigit().weight(.semibold))
                        .shadow(color: .black, radius: 3)
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.black.opacity(style.labelShade), in: .capsule)
                        .position(x: min(max(width * point, 24), width - 24), y: style.labelY)
                }
            }
            .onContinuousHover { phase in
                if case .active(let location) = phase { hover = clamp(location.x / width) } else { hover = nil }
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    drag = clamp(value.location.x / width)
                    isScrubbing = true
                }
                .onEnded { value in
                    if length > 0 { seek(clamp(value.location.x / width) * length) }
                    drag = nil
                    isScrubbing = false
                })
        }
        .frame(height: style.height)
        // The bar can be hidden in the middle of a drag.
        .onDisappear { isScrubbing = false }
        .accessibilityElement()
        .accessibilityLabel("Timeline")
        .accessibilityValue(Timecode.string(elapsed))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 10.0 : -10.0
            seek(min(max(elapsed + step, 0), length))
        }
    }

    private func fraction(_ seconds: Double) -> Double {
        length > 0 ? clamp(seconds / length) : 0
    }

    private func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}
