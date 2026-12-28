import HBOMinCore
import SwiftUI

/// A bar that thickens under the pointer, showing the time it points at.
struct Scrubber: View {
    let elapsed, buffered, length: Double
    @Binding var isScrubbing: Bool
    let seek: (Double) -> Void

    @State private var hover: Double?
    @State private var drag: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let played = drag ?? fraction(elapsed)
            let active = drag != nil || hover != nil
            let thickness = active ? 10.0 : 6.0
            ZStack(alignment: .leading) {
                Rectangle().fill(.white.opacity(0.2)).frame(height: thickness)
                Rectangle().fill(.white.opacity(0.2)).frame(width: width * fraction(buffered), height: thickness)
                Rectangle().fill(.white).frame(width: width * played, height: thickness)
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
                        .fixedSize()
                        .position(x: min(max(width * point, 24), width - 24), y: -26)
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
        .frame(height: 20)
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
