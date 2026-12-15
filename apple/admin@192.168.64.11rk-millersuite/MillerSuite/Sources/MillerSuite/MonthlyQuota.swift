import Foundation

/// A free-tier allowance that resets each calendar month, counted in distinct items (photos, files) so that going back
/// to something already counted this month costs nothing. Local to the device; entitled people never consult it.
public final class SuiteMonthlyQuota: @unchecked Sendable {
    public let limit: Int
    private let key: String
    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    public init(key: String, limit: Int, defaults: UserDefaults = .standard,
                calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() }) {
        self.key = key; self.limit = limit; self.defaults = defaults; self.calendar = calendar; self.now = now
    }

    private var monthKey: String {
        let c = calendar.dateComponents([.year, .month], from: now())
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
    private var storageKey: String { "suite.quota.\(key)" }

    private func load() -> (month: String, ids: [String]) {
        guard let d = defaults.dictionary(forKey: storageKey), d["month"] as? String == monthKey,
              let ids = d["ids"] as? [String] else { return (monthKey, []) }
        return (monthKey, ids)
    }

    /// Distinct items counted so far this month.
    public var used: Int { lock.lock(); defer { lock.unlock() }; return load().ids.count }
    public var remaining: Int { max(0, limit - used) }
    public var isExhausted: Bool { used >= limit }

    /// Whether this item may be worked on: already counted this month, or there is room left. Counts nothing.
    public func allows(_ itemID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let s = load(); return s.ids.contains(itemID) || s.ids.count < limit
    }

    /// Counts the item. Returns false (and counts nothing) when it is new and the month's allowance is spent.
    @discardableResult
    public func consume(_ itemID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var s = load()
        if s.ids.contains(itemID) { return true }
        guard s.ids.count < limit else { return false }
        s.ids.append(itemID)
        defaults.set(["month": s.month, "ids": s.ids], forKey: storageKey)
        return true
    }
}
