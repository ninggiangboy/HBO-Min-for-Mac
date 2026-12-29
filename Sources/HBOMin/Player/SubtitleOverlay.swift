import AVFoundation
import HBOMinCore
import SwiftUI

/// Draws subtitles from a file over the picture. The player can only draw those inside the stream.
struct SubtitleOverlay: View {
    let subtitles: ImportedSubtitles
    let native: NativePlayer
    let video: AVPlayer
    let size: CGSize
    /// Nil while the control bar is hidden.
    let barHeight: Double?
    /// Where to stand instead, above the title's own subtitles when both are shown.
    var bottom: Double?

    var body: some View {
        let place = SubtitleLift.overlay(width: size.width, height: size.height,
                                         pictureRatio: native.pictureRatio, barHeight: barHeight)
        // The player's published clock moves twice a second, which is too coarse for speech.
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let start = native.offer?.programmeStart ?? 0
            if native.isSettled, let text = subtitles.text(at: video.currentTime().seconds - start) {
                Text(text)
                    .font(.system(size: place.picture * 0.05 * Double(native.subtitleSize) / 100, weight: .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.6), in: .rect(cornerRadius: 6))
                    .frame(maxWidth: place.picture * native.pictureRatio * 0.8)
            }
        }
        .padding(.bottom, bottom ?? place.bottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false)
    }
}
