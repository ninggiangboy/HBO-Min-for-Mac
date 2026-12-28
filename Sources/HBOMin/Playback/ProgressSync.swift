import Foundation
import HBOMinCore

/// Tells the service where one playback has got to, so other devices can carry on from there.
/// Does nothing until the viewer allows it with `Preference.syncProgress`.
@MainActor
final class ProgressSync {
    private static let appSession = UUID().uuidString.lowercased()
    /// Seconds of actual watching before anything is recorded, so a stray click changes nothing.
    private static let threshold = 10

    private let native: NativePlayer
    private let item: CatalogItem
    private let offer: PlaybackOffer
    private let session: String
    private let client: ProgressClient
    private var watcher: Task<Void, Never>?
    private var watched = 0
    private var interval = 60.0
    private var due = Date.now

    init(native: NativePlayer, item: CatalogItem, offer: PlaybackOffer, session: String, client: ProgressClient) {
        (self.native, self.item, self.offer, self.session, self.client) = (native, item, offer, session, client)
    }

    func start() {
        watcher = Task { [weak self] in
            var wasPlaying = false
            var previous: Double?
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled, self.native.isSettled else { continue }
                let (time, playing) = (self.native.time, self.native.isPlaying)
                if playing { self.watched += 1 }
                // Report on a pause or a jump at once, otherwise as often as the service asks.
                let jumped = previous.map { abs(time - $0) > 5 } ?? false
                if self.watched >= Self.threshold, (wasPlaying && !playing) || jumped || (playing && .now >= self.due) {
                    await self.send(time)
                }
                (wasPlaying, previous) = (playing, time)
            }
        }
    }

    /// Call while the player still exists: it reads the final time before returning.
    /// Nil when nothing is to be sent.
    func finish() -> Task<Void, Never>? {
        watcher?.cancel()
        let time = native.time
        let worthKeeping = watched >= Self.threshold && UserDefaults.standard.bool(forKey: Preference.syncProgress)
        watched = 0
        return worthKeeping ? Task { await self.send(time) } : nil
    }

    private func send(_ time: Double) async {
        guard UserDefaults.standard.bool(forKey: Preference.syncProgress),
              let body = ProgressReport.body(item: item, offer: offer, time: time,
                                             appSession: Self.appSession, playbackSession: session)
        else { return }
        due = .now + interval
        let reply = await client.send(body)
        if let seconds = reply.nextInterval {
            interval = seconds
            due = .now + interval
        }
        AppLog.playback("progress \(reply.status.map(String.init) ?? "none")")
    }
}
