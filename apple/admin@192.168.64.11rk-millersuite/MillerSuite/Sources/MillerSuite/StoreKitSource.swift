#if canImport(StoreKit)
import Foundation
import StoreKit

/// Reads this app's own suite subscriptions from StoreKit 2 and hands back Apple's raw JWS.
/// Everything is verified again by `SuiteVerifier`; nothing here decides access.
public struct StoreKitSuiteSource: SuiteOwnSource {
    private let bundleID: String
    public init(bundleID: String) { self.bundleID = bundleID }

    public func currentTransactions() async -> [SuiteJWSPair] {
        var out: [SuiteJWSPair] = []
        for await result in Transaction.currentEntitlements {
            guard let id = SuiteProductID.parse(result.unsafePayloadValue.productID), id.belongs(to: bundleID) else { continue }
            let tx = result.unsafePayloadValue
            var renewal: String?
            if let product = try? await Product.products(for: [tx.productID]).first,
               let statuses = try? await product.subscription?.status {
                for s in statuses {
                    if case .verified(let t) = s.transaction, t.originalID == tx.originalID { renewal = s.renewalInfo.jwsRepresentation }
                }
            }
            out.append(SuiteJWSPair(transaction: result.jwsRepresentation, renewal: renewal))
        }
        return out
    }

    /// Products this app should offer for sale in a paywall.
    public static func productIDs(bundleID: String, family: AppFamily) -> [String] {
        SuiteProductID.sellable(in: family).flatMap { tier in
            [SuitePeriod.monthly, .yearly].map { SuiteProductID(bundleID: bundleID, tier: tier, period: $0).string }
        }
    }
}
#endif
