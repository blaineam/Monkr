import Testing
import Foundation
@testable import MillerSuite

@Suite struct MonthlyQuotaTests {
    private func make(limit: Int = 3, now: @escaping @Sendable () -> Date) -> SuiteMonthlyQuota {
        let d = UserDefaults(suiteName: "quota-test-\(UUID().uuidString)")!
        return SuiteMonthlyQuota(key: "edits", limit: limit, defaults: d, now: now)
    }
    private func date(_ y: Int, _ m: Int, _ day: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: day, hour: 12))!
    }

    @Test func countsDistinctItemsUpToTheLimit() {
        let q = make { Date() }
        #expect(q.consume("a")); #expect(q.consume("b")); #expect(q.consume("c"))
        #expect(!q.consume("d"))
        #expect(q.used == 3); #expect(q.isExhausted); #expect(q.remaining == 0)
    }
    @Test func anItemAlreadyCountedIsFree() {
        let q = make(limit: 1) { Date() }
        #expect(q.consume("a")); #expect(q.consume("a")); #expect(q.allows("a")); #expect(!q.allows("b"))
    }
    @Test func resetsInANewMonth() {
        nonisolated(unsafe) var t = date(2026, 12, 31)
        let q = make(limit: 1) { t }
        #expect(q.consume("a")); #expect(!q.consume("b"))
        t = date(2027, 1, 1)
        #expect(q.used == 0); #expect(q.consume("b"))
    }
}
