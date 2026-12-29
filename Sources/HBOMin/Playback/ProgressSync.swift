import Foundation
import HBOMinCore

/// Keeps where one playback has got to on this Mac. Unless the viewer turned `Preference.syncProgress`
/// off, also tells the service, so other devices can carry on from there.
@MainActor
final class ProgressSync {
    private static let appSession = UUID().uuidString.lowercased()
    /// Seconds of actual watching before anything is recorded, so a stray click changes nothing.
    private static let threshold = 10
    /// Seconds between saves on this Mac, which is as much as a crash can lose.
    private static let keepInterval = 10.0

    private let native: NativePlayer
    private let item: CatalogItem
    private let offer: PlaybackOffer
    private let session: String
    private let client: ProgressClient
    private let history: WatchHistory
    private var watcher: Task<Void, Never>?
    private var watched = 0
    private var interval = 60.0
    private var due = Date.now, keepDue = Date.now

    init(native: NativePlayer, item: CatalogItem, offer: PlaybackOffer, session: String, client: ProgressClient,
         history: WatchHistory) {
        (self.native, self.item, self.offer, self.session, self.client, self.history)
            = (native, item, offer, session, client, history)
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
                let moved = (wasPlaying && !playing) || jumped
                if self.watched >= Self.threshold {
                    if moved || (playing && .now >= self.keepDue) { self.keep(time) }
                    if moved || (playing && .now >= self.due) { await self.send(time) }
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
        let worthKeeping = watched >= Self.threshold
        watched = 0
        guard worthKeeping else { return nil }
        keep(time)
        return UserDefaults.standard.bool(forKey: Preference.syncProgress) ? Task { await self.send(time) } : nil
    }

    private func keep(_ time: Double) {
        keepDue = .now + Self.keepInterval
        guard let place = WatchPlace(time: time, offer: offer) else { return }
        store { try history.record(place, of: item, duration: offer.programmeDuration) }
    }

    private func store(_ save: () throws -> Void) {
        do { try save() } catch { AppLog.playback("place not saved, error \((error as NSError).code)") }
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
        if let status = reply.status, 200..<300 ~= status, let place = WatchPlace(time: time, offer: offer) {
            store { try history.noteAccepted(place, of: item) }
        }
        AppLog.playback("progress \(reply.status.map(String.init) ?? "none")")
    }
}
