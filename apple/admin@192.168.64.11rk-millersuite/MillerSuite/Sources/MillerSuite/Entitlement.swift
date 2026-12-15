import Foundation

public enum SuiteEnvironment: String, Codable, Sendable { case production = "Production", sandbox = "Sandbox", xcode = "Xcode" }

/// The portable entitlement. Its authority is the Apple JWS it carries, not these derived fields:
/// `SuiteVerifier` rebuilds them from the JWS before anything is trusted.
public struct SuiteEntitlement: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var tier: SuiteTier
    public var productID: String
    public var sourceBundleID: String
    public var originalTransactionID: String
    public var expiresAt: Date
    public var willAutoRenew: Bool
    /// Billing-retry grace from the renewal info, if Apple reported one.
    public var graceExpiresAt: Date?
    public var environment: SuiteEnvironment
    public var transactionJWS: String
    public var renewalJWS: String?

    public init(version: Int = SuiteEntitlement.currentVersion, tier: SuiteTier, productID: String, sourceBundleID: String,
                originalTransactionID: String, expiresAt: Date, willAutoRenew: Bool, graceExpiresAt: Date? = nil,
                environment: SuiteEnvironment, transactionJWS: String, renewalJWS: String? = nil) {
        self.version = version; self.tier = tier; self.productID = productID; self.sourceBundleID = sourceBundleID
        self.originalTransactionID = originalTransactionID; self.expiresAt = expiresAt; self.willAutoRenew = willAutoRenew
        self.graceExpiresAt = graceExpiresAt; self.environment = environment
        self.transactionJWS = transactionJWS; self.renewalJWS = renewalJWS
    }

    /// Days of honour past `expiresAt` for a subscription that is still set to renew (Apple's billing-retry window).
    public static let renewingGraceDays = 16
    /// Within this many days of the end, the paywall should suggest refreshing.
    public static let refreshHintDays = 3

    /// The moment access really ends.
    public var accessEndsAt: Date {
        if let grace = graceExpiresAt, grace > expiresAt { return grace }
        return willAutoRenew ? expiresAt.addingTimeInterval(TimeInterval(Self.renewingGraceDays * 86_400)) : expiresAt
    }

    public func isActive(at now: Date) -> Bool { now < accessEndsAt }

    /// True once the paid period is over or near its end, so the paywall can say "open <source app> to refresh".
    public func needsRefreshHint(at now: Date) -> Bool {
        now >= expiresAt.addingTimeInterval(-TimeInterval(Self.refreshHintDays * 86_400))
    }

    /// Which of two verified entitlements to keep: later end first, then higher tier.
    public func isBetter(than other: SuiteEntitlement) -> Bool {
        if accessEndsAt != other.accessEndsAt { return accessEndsAt > other.accessEndsAt }
        return tier > other.tier
    }

    public func covers(family: AppFamily, at now: Date) -> Bool { isActive(at: now) && tier.covers(family) }

    public func encoded() throws -> Data {
        let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys]
        return try e.encode(self)
    }
    public static func decode(_ data: Data) throws -> SuiteEntitlement {
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        return try d.decode(SuiteEntitlement.self, from: data)
    }
}
