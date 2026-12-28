/// Keeps subtitles readable while controls cover the bottom of the player.
public enum SubtitleLift {
    /// The line to draw subtitles on, in percent from the top of the picture, or nil to leave them
    /// where they are because the bar does not reach them.
    public static func linePercent(width: Double, height: Double, pictureRatio: Double,
                                   barHeight: Double) -> Double? {
        guard width > 0, height > 0, pictureRatio > 0 else { return nil }
        let picture = min(height, width / pictureRatio)
        let barTop = (height - barHeight - (height - picture) / 2) / picture * 100
        // Subtitles normally end a little above the picture's bottom edge.
        guard barTop < 95 else { return nil }
        // The line is the top of the cue, so leave room for two lines of text under it.
        return max(barTop - 12, 50)
    }
}
