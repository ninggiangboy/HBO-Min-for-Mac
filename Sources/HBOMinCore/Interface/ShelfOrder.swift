import Foundation

/// The ways to sort a list of everything there is. The service itself only sorts by title.
public enum ShelfOrder: CaseIterable, Sendable {
    case title, released, added

    /// `items` come in the order of their titles, which also decides between equal dates.
    public func sorted(_ items: [CatalogItem], now: Date = .now) -> [CatalogItem] {
        let date: (CatalogItem) -> Date? = switch self {
        case .title: { _ in nil }
        case .released: \.released
        case .added: \.added
        }
        // Newest first. Those without a date come last, and so do those still to come, which the
        // service lists too.
        return items.enumerated()
            .map { index, item in
                (index: index, date: date(item).flatMap { $0 <= now ? $0 : nil } ?? .distantPast, item: item)
            }
            .sorted { ($1.date, $0.index) < ($0.date, $1.index) }
            .map(\.item)
    }

    /// The order `step` places from this one, or this one again at either end.
    public func neighbour(step: Int) -> Self {
        let all = Self.allCases
        return all[min(max(all.firstIndex(of: self)! + step, 0), all.count - 1)]
    }
}
