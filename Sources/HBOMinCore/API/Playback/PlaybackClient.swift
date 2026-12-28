import Foundation

/// The service answered without a stream AVPlayer can play.
public struct NoStreamError: Error, Equatable {
    /// Nil when the call could not be made at all.
    public var status: Int?
}

/// Asks the playback service for a stream.
@MainActor
public struct PlaybackClient {
    private let transport: any ServiceTransport

    public init(transport: any ServiceTransport) {
        self.transport = transport
    }

    public func offer(editID: String, session: String) async throws -> PlaybackOffer {
        let reply = await transport.requestPlayback(body: try PlaybackRequest.body(editID: editID, sessionID: session),
                                                    client: PlaybackRequest.clientHeader,
                                                    device: PlaybackRequest.deviceHeader)
        guard let reply, reply.status == 200, let offer = PlaybackOffer(data: reply.body)
        else { throw NoStreamError(status: reply?.status) }
        return offer
    }
}
