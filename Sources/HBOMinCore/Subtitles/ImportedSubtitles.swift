import Foundation

/// Subtitles the viewer added to one title from a file, and how they are shown.
public struct ImportedSubtitles: Codable, Equatable, Sendable {
    /// Name of the file they came from.
    public var name: String
    public var cues: [SubtitleCue]
    /// Seconds to show them later than the file says. Negative shows them earlier.
    public var delay = 0.0
    public var isShown = true

    /// Nil when the file holds no subtitles that can be read.
    public init?(name: String, data: Data) {
        let cues = SubtitleFile.cues(in: data)
        guard !cues.isEmpty else { return nil }
        (self.name, self.cues) = (name, cues)
    }

    /// What to show at a time in the programme. Lines that overlap are stacked.
    public func text(at time: Double) -> String? {
        let moment = time - delay
        let lines = cues.prefix { $0.start <= moment }.filter { moment < $0.end }.map(\.text)
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

/// Keeps imported subtitles between viewings, one file per title.
public struct SubtitleStore: Sendable {
    private let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public func load(_ title: String) -> ImportedSubtitles? {
        guard let data = try? Data(contentsOf: file(title)) else { return nil }
        return try? JSONDecoder().decode(ImportedSubtitles.self, from: data)
    }

    public func save(_ subtitles: ImportedSubtitles, for title: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(subtitles).write(to: file(title), options: .atomic)
    }

    /// The title's ID comes from the service, so it must not be able to point outside the folder.
    private func file(_ title: String) -> URL {
        let name = title.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(["-"])) ?? "title"
        return folder.appending(path: name + ".json")
    }
}
