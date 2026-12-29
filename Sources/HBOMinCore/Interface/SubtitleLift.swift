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

    /// Height of the picture inside the view, and the space to leave under subtitles the app draws
    /// itself, measured from the bottom of the view. Pass no bar height while the bar is hidden.
    public static func overlay(width: Double, height: Double, pictureRatio: Double,
                               barHeight: Double?) -> (picture: Double, bottom: Double) {
        guard width > 0, height > 0, pictureRatio > 0 else { return (0, 0) }
        let picture = min(height, width / pictureRatio)
        return (picture, max((height - picture) / 2 + picture * 0.05, barHeight ?? 0))
    }

    /// Where two subtitles meet when both are shown: the player's own hang down from `line`, in
    /// percent from the top of the picture, and the app's stand on `bottom`, measured from the
    /// bottom of the view. `scale` is the size of the text, where 1 is the usual one.
    public static func pair(width: Double, height: Double, pictureRatio: Double, barHeight: Double?,
                            scale: Double) -> (line: Double, bottom: Double)? {
        guard width > 0, height > 0, pictureRatio > 0 else { return nil }
        let (picture, clear) = overlay(width: width, height: height, pictureRatio: pictureRatio, barHeight: barHeight)
        let band = (height - picture) / 2
        // Two lines of the player's text fit under the line.
        let line = max(100 - (clear - band) / picture * 100 - 12 * scale, 50)
        return (line, band + picture * (1 - line / 100))
    }
}
