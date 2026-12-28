import Foundation

public struct PlaybackStats: Equatable, Sendable {
    public var width, height, droppedFrames, totalFrames: Int

    public init?(_ text: String) {
        let parts = text.split(separator: " ").compactMap { Int($0) }
        guard parts.count == 4 else { return nil }
        (width, height, droppedFrames, totalFrames) = (parts[0], parts[1], parts[2], parts[3])
    }

    public var summary: String {
        String(localized: "\(String(width))×\(String(height)), \(String(droppedFrames)) of \(String(totalFrames)) frames dropped")
    }
}
