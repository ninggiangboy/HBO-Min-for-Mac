/// What came of one progress report.
public struct ProgressReply: Equatable, Sendable {
    /// Nil when the call could not be made at all.
    public var status: Int?
    /// Seconds the service asks to wait before the next report.
    public var nextInterval: Double?
}

/// Sends the service where the viewer has got to.
@MainActor
public struct ProgressClient {
    private let transport: any ServiceTransport

    public init(transport: any ServiceTransport) {
        self.transport = transport
    }

    /// `report` comes from `ProgressReport.body`.
    public func send(_ report: String) async -> ProgressReply {
        let reply = await transport.post(ProgressReport.path, body: report)
        return ProgressReply(status: reply?.status,
                             nextInterval: reply.flatMap { ProgressReport.nextInterval(from: $0.body) })
    }
}
