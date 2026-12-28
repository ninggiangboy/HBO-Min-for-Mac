import Foundation

/// Append-only files in Application Support, readable only by the current user.
struct AppFiles {
    static let folder = URL.applicationSupportDirectory.appending(path: "HBO Min")

    static func append(_ line: String, to name: String) {
        let manager = FileManager.default
        let file = folder.appending(path: name)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
            if !manager.fileExists(atPath: file.path) {
                manager.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            }
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data((line + "\n").utf8))
        } catch {
            NSLog("HBO Min: cannot write %@: %@", name, error.localizedDescription)
        }
    }
}
