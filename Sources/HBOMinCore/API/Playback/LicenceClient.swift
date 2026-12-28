import Foundation

/// Fetches what FairPlay needs from the addresses a stream came with. These calls carry no session,
/// so they go straight out instead of through `ServiceTransport`.
public struct LicenceClient: Sendable {
    public typealias Loader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let certificateURL, licenseURL: URL
    private let load: Loader

    public init(offer: PlaybackOffer, load: @escaping Loader = { try await URLSession.shared.data(for: $0) }) {
        (certificateURL, licenseURL, self.load) = (offer.certificate, offer.license, load)
    }

    public func certificate() async throws -> Data {
        try await body(URLRequest(url: certificateURL), step: "certificate")
    }

    /// Exchanges the system's challenge for the key's response.
    public func key(challenge: Data, keyIdentifier: String) async throws -> Data {
        var post = URLRequest(url: licenseURL)
        post.httpMethod = "POST"
        post.setValue("application/json", forHTTPHeaderField: "Content-Type")
        post.setValue(Site.origin, forHTTPHeaderField: "Origin")
        post.setValue(Site.start, forHTTPHeaderField: "Referer")
        post.httpBody = try FairPlay.licenseBody(challenge: challenge, keyIdentifier: keyIdentifier)
        guard let key = FairPlay.contentKey(from: try await body(post, step: "licence")) else {
            throw NSError(domain: "licence-format", code: 0)
        }
        return key
    }

    /// The error's domain names the step, because the log keeps only the domain and the code.
    private func body(_ request: URLRequest, step: String) async throws -> Data {
        let (data, response) = try await load(request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw NSError(domain: "\(step)-http", code: code) }
        return data
    }
}
