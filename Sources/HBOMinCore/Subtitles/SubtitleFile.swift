import Foundation

/// One subtitle, in seconds on the clock of the programme.
public struct SubtitleCue: Codable, Equatable, Sendable {
    public var start, end: Double
    public var text: String
}

/// Reads SubRip (.srt) and WebVTT (.vtt) files.
public enum SubtitleFile {
    public static let extensions = ["srt", "vtt"]

    /// The cues in the order they are shown. Empty when the file holds none.
    public static func cues(in data: Data) -> [SubtitleCue] {
        guard let text = decode(data) else { return [] }
        let lines = text.replacing("\r\n", with: "\n").replacing("\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
        let timings = lines.indices.compactMap { index in timing(lines[index]).map { (index, $0) } }
        return timings.enumerated().compactMap { order, entry in
            let (index, (start, end)) = entry
            let isLast = order + 1 == timings.count
            let block = lines[(index + 1)..<(isLast ? lines.count : timings[order + 1].0)]
            var body = block.prefix { !isBlank($0) }
            // Without a blank line in between, the number of the next cue ends up in this one.
            if !isLast, body.count == block.count, let last = body.last, Int(last.trimmingCharacters(in: .whitespaces)) != nil {
                body.removeLast()
            }
            let words = plain(body.joined(separator: "\n"))
            return end > start && !words.isEmpty ? SubtitleCue(start: start, end: end, text: words) : nil
        }
        .sorted { $0.start < $1.start }
    }

    /// Many files are not Unicode, so the encoding is worked out from the bytes when UTF-8 does not fit.
    private static func decode(_ data: Data) -> String? {
        let text: String
        if let unicode = String(data: data, encoding: .utf8) {
            text = unicode
        } else {
            var found: NSString?
            _ = NSString.stringEncoding(for: data, encodingOptions: [.allowLossyKey: false],
                                        convertedString: &found, usedLossyConversion: nil)
            guard let found else { return nil }
            text = found as String
        }
        // The old Vietnamese encoding stores tone marks apart from their letters.
        return text.precomposedStringWithCanonicalMapping
    }

    private static func timing(_ line: Substring) -> (Double, Double)? {
        guard line.contains("-->") else { return nil }
        let times = line.matches(of: /(?:(\d+):)?(\d{1,2}):(\d{1,2})(?:[,.](\d+))?/).map { match in
            let (_, hours, minutes, seconds, fraction) = match.output
            return (Double(hours ?? "0") ?? 0) * 3600 + (Double(minutes) ?? 0) * 60
                + (Double("\(seconds).\(fraction ?? "0")") ?? 0)
        }
        return times.count >= 2 ? (times[0], times[1]) : nil
    }

    private static func isBlank(_ line: Substring) -> Bool {
        line.allSatisfy(\.isWhitespace)
    }

    /// Drops the styling tags of both formats and the position codes some .srt files carry.
    private static func plain(_ text: String) -> String {
        var text = text.replacing(/<\/?[A-Za-z][^>]*>|<\d[\d:.]*>|\{\\[^}]*\}/, with: "")
        for (entity, character) in [("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&lrm;", ""), ("&rlm;", ""), ("&amp;", "&")] {
            text = text.replacing(entity, with: character)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
