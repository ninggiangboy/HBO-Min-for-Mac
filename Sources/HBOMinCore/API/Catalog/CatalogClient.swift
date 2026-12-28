import Foundation

public enum CatalogError: LocalizedError, Equatable {
    case signedOut, failed(Int)

    public var errorDescription: String? {
        switch self {
        case .signedOut: String(localized: "The library could not be read. Sign in, then try again.")
        case .failed(let status): String(localized: "The catalog server returned error \(String(status)).")
        }
    }
}

/// Reads the catalog and the account's profile, and keeps My List.
@MainActor
public struct CatalogClient {
    private static let attempts = 15

    private let transport: any ServiceTransport
    private let retryDelay: Duration

    public init(transport: any ServiceTransport, retryDelay: Duration = .seconds(1)) {
        (self.transport, self.retryDelay) = (transport, retryDelay)
    }

    public func page(_ path: String) async throws -> CatalogPage {
        let reply = try await get(path)
        guard reply.status == 200, let page = Catalog.page(from: reply.body)
        else { throw CatalogError.failed(reply.status) }
        return page
    }

    /// The episode after this one, when there is one.
    public func video(after videoID: String) async -> CatalogItem? {
        guard let reply = try? await get(CatalogPath.nextVideos(after: videoID)), reply.status == 200
        else { return nil }
        return Catalog.videos(from: reply.body).first { $0.editID != nil }
    }

    /// The name of the profile in use, when the account answers.
    public func profileName() async -> String? {
        guard let user = try? await get(CatalogPath.account), user.status == 200,
              let profiles = try? await get(CatalogPath.profiles), profiles.status == 200
        else { return nil }
        return Catalog.profileName(user: user.body, profiles: profiles.body)
    }

    /// Puts a series or film in My List, or takes it out. False when the service did not accept it.
    public func setSaved(_ saved: Bool, showID: String) async -> Bool {
        let path = CatalogPath.listed(showID: showID)
        let reply = saved ? await transport.post(path, body: "") : await transport.delete(path)
        return reply.map { 200..<300 ~= $0.status } ?? false
    }

    private func get(_ path: String) async throws -> ServiceReply {
        var reply: ServiceReply?
        // The call itself fails while the page is still loading.
        for attempt in 1...Self.attempts where reply == nil {
            reply = await transport.get(path)
            if reply == nil && attempt < Self.attempts { try await Task.sleep(for: retryDelay) }
        }
        try Task.checkCancellation()
        // Status 0 means the site never made a catalog call of its own: nobody is signed in.
        guard let reply, ![0, 401, 403].contains(reply.status) else { throw CatalogError.signedOut }
        return reply
    }
}
