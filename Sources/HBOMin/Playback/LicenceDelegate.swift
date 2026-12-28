import AVFoundation
import HBOMinCore
import Synchronization

/// Answers the system's key requests with what the licence server sends.
final class LicenceDelegate: NSObject, AVContentKeySessionDelegate, @unchecked Sendable {
    private let client: LicenceClient
    private let report: @Sendable (String) -> Void
    /// The requests answered so far, by key, for renewing them.
    private let answered = Mutex<[String: AVContentKeyRequest]>([:])

    init(client: LicenceClient, report: @escaping @Sendable (String) -> Void) {
        (self.client, self.report) = (client, report)
    }

    /// Asks for every key again while the present ones still work.
    func renewKeys(of session: AVContentKeySession) {
        for request in answered.withLock({ Array($0.values) }) {
            session.renewExpiringResponseData(for: request)
        }
    }

    func contentKeySession(_ session: AVContentKeySession, didProvide keyRequest: AVContentKeyRequest) {
        answer(keyRequest, as: "accepted")
    }

    func contentKeySession(_ session: AVContentKeySession,
                           didProvideRenewingContentKeyRequest keyRequest: AVContentKeyRequest) {
        answer(keyRequest, as: "renewed")
    }

    /// Asked when an answer came too late or had already run out. A fresh one can still work.
    func contentKeySession(_ session: AVContentKeySession, shouldRetry keyRequest: AVContentKeyRequest,
                           reason retryReason: AVContentKeyRequest.RetryReason) -> Bool {
        report("retry \(retryReason.rawValue)")
        return true
    }

    func contentKeySession(_ session: AVContentKeySession, contentKeyRequest keyRequest: AVContentKeyRequest,
                           didFailWithError error: any Error) {
        report("rejected \((error as NSError).domain) \((error as NSError).code)")
    }

    private func answer(_ keyRequest: AVContentKeyRequest, as outcome: String) {
        let request = keyRequest
        Task { [self] in
            do {
                let keyID = request.identifier as? String ?? ""
                let key = try await key(for: request, keyID: keyID)
                request.processContentKeyResponse(AVContentKeyResponse(fairPlayStreamingKeyResponseData: key))
                answered.withLock { $0[keyID] = request }
                report(outcome)
            } catch {
                report("failed \((error as NSError).domain) \((error as NSError).code)")
                request.processContentKeyResponseError(error)
            }
        }
    }

    /// A lost connection is tried again. A refusal is not, because it would be repeated.
    private func key(for request: AVContentKeyRequest, keyID: String) async throws -> Data {
        var tries = 0
        while true {
            do {
                let application = try await client.certificate()
                let challenge = try await request.makeStreamingContentKeyRequestData(
                    forApp: application, contentIdentifier: FairPlay.contentIdentifier(for: keyID))
                return try await client.key(challenge: challenge, keyIdentifier: keyID)
            } catch let error as URLError where tries < 2 {
                tries += 1
                report("retry after \(error.code.rawValue)")
                try await Task.sleep(for: .seconds(tries))
            }
        }
    }
}
