import Foundation

/// An answer from the service, as the signed-in page received it.
public struct ServiceReply: Equatable, Sendable {
    /// Zero when the site has not made a call of its own whose session could be reused.
    public var status: Int
    public var body: Data

    public init(status: Int, body: Data) {
        (self.status, self.body) = (status, body)
    }
}

/// The only way the app talks to the service. The app target implements it inside the signed-in
/// page; tests replace it with canned answers.
///
/// Every call returns nil when it could not be made at all, for example while the page is loading.
@MainActor
public protocol ServiceTransport: AnyObject {
    func get(_ path: String) async -> ServiceReply?
    func post(_ path: String, body: String) async -> ServiceReply?
    func delete(_ path: String) async -> ServiceReply?
    /// Asks for a stream as the device named by the two headers.
    func requestPlayback(body: String, client: String, device: String) async -> ServiceReply?
}
