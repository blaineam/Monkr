import Foundation

/// Rebuilds a `SuiteEntitlement` from Apple's JWS pair and refuses anything that does not check out.
/// Stored or synced entitlements are never trusted as stored: every one goes through here.
public struct SuiteVerifier: Sendable {
    public let trust: SuiteTrust
    public let allowedBundleIDs: Set<String>
    public let acceptedEnvironments: Set<SuiteEnvironment>

    /// `acceptedEnvironments`: production builds pass `[.production]`; debug builds may add sandbox/Xcode.
    public init(trust: SuiteTrust, allowedBundleIDs: Set<String>, acceptedEnvironments: Set<SuiteEnvironment> = [.production]) {
        self.trust = trust; self.allowedBundleIDs = allowedBundleIDs; self.acceptedEnvironments = acceptedEnvironments
    }

    private struct TxPayload: Decodable {
        var bundleId: String, productId: String, originalTransactionId: String
        var expiresDate: Double?, revocationDate: Double?, environment: String?
    }
    private struct RenewalPayload: Decodable {
        var originalTransactionId: String?, autoRenewStatus: Int?, gracePeriodExpiresDate: Double?
    }

    public func verify(transactionJWS: String, renewalJWS: String?, at now: Date = Date()) throws -> SuiteEntitlement {
        let tx = try CompactJWS(transactionJWS)
        try verifySignature(tx, trust: trust, at: now)
        guard let p = try? JSONDecoder().decode(TxPayload.self, from: tx.payload) else { throw SuiteError.malformed }
        guard allowedBundleIDs.contains(p.bundleId), !SuiteCatalog.isForeverFree(p.bundleId) else { throw SuiteError.wrongBundle(p.bundleId) }
        guard let product = SuiteProductID.parse(p.productId), product.belongs(to: p.bundleId) else { throw SuiteError.notASuiteProduct(p.productId) }
        guard p.revocationDate == nil else { throw SuiteError.revoked }
        guard let env = SuiteEnvironment(rawValue: p.environment ?? ""), acceptedEnvironments.contains(env) else {
            throw SuiteError.wrongEnvironment(p.environment ?? "none")
        }
        guard let exp = p.expiresDate else { throw SuiteError.malformed }

        var renews = false
        var grace: Date?
        if let renewalJWS {
            let r = try CompactJWS(renewalJWS)
            try verifySignature(r, trust: trust, at: now)
            guard let rp = try? JSONDecoder().decode(RenewalPayload.self, from: r.payload),
                  rp.originalTransactionId == p.originalTransactionId else { throw SuiteError.renewalMismatch }
            renews = rp.autoRenewStatus == 1
            grace = rp.gracePeriodExpiresDate.map { Date(timeIntervalSince1970: $0 / 1000) }
        }
        let e = SuiteEntitlement(tier: product.tier, productID: p.productId, sourceBundleID: p.bundleId,
                                 originalTransactionID: p.originalTransactionId,
                                 expiresAt: Date(timeIntervalSince1970: exp / 1000), willAutoRenew: renews,
                                 graceExpiresAt: grace, environment: env, transactionJWS: transactionJWS, renewalJWS: renewalJWS)
        guard e.isActive(at: now) else { throw SuiteError.expired }
        return e
    }
}
