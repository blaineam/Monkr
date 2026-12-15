import Foundation

/// What each app implements so the Suite can plug into its own unlock. Apps keep their existing stores.
public protocol SuiteAppEntitlement: Sendable {
    var appID: String { get }
    /// The app's own one-time unlock(s); informational, for paywall copy.
    var ownProductIDs: [String] { get }
    func hasOwnEntitlement() async -> Bool
}

/// The app's own StoreKit purchases of suite products, as raw JWS.
public protocol SuiteOwnSource: Sendable {
    func currentTransactions() async -> [SuiteJWSPair]
}

public struct SuiteJWSPair: Equatable, Sendable {
    public var transaction: String, renewal: String?
    public init(transaction: String, renewal: String?) { self.transaction = transaction; self.renewal = renewal }
}

/// Collects, verifies, merges and shares the entitlement.
public actor SuiteAccess {
    private let verifier: SuiteVerifier
    private let stores: [SuiteEntitlementStore]
    private let own: SuiteOwnSource?
    private let catalog: SuiteCatalog
    private let clock: @Sendable () -> Date
    public private(set) var current: SuiteEntitlement?
    public private(set) var lastErrors: [String] = []

    public init(verifier: SuiteVerifier, stores: [SuiteEntitlementStore], own: SuiteOwnSource? = nil,
                catalog: SuiteCatalog, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.verifier = verifier; self.stores = stores; self.own = own; self.catalog = catalog; self.clock = clock
    }

    /// Re-reads every source, drops what fails verification, keeps the best, and writes it back to stores that are behind.
    @discardableResult
    public func refresh() async -> SuiteEntitlement? {
        let now = clock()
        var errors: [String] = []
        var best: SuiteEntitlement?
        var perStore: [(SuiteEntitlementStore, SuiteEntitlement?)] = []

        func consider(_ tx: String, _ renewal: String?) -> SuiteEntitlement? {
            do {
                let e = try verifier.verify(transactionJWS: tx, renewalJWS: renewal, at: now)
                if best == nil || e.isBetter(than: best!) { best = e }
                return e
            } catch { errors.append("verify: \(error)"); return nil }
        }

        for pair in await own?.currentTransactions() ?? [] { _ = consider(pair.transaction, pair.renewal) }
        for store in stores {
            do {
                if let stored = try await store.load() {
                    perStore.append((store, consider(stored.transactionJWS, stored.renewalJWS)))
                } else { perStore.append((store, nil)) }
            } catch { errors.append("\(store.name): \(error)"); perStore.append((store, nil)) }
        }
        if let best {
            for (store, held) in perStore where held == nil || best.isBetter(than: held!) {
                do { try await store.save(best) } catch { errors.append("\(store.name) save: \(error)") }
            }
        }
        current = best
        lastErrors = errors
        return best
    }

    /// Whether the suite entitlement covers the app with this bundle id right now.
    public func covers(bundleID: String) -> Bool {
        guard let family = catalog.family(of: bundleID), let current else { return false }
        return current.covers(family: family, at: clock())
    }

    /// Whether the current entitlement carries a benefit (e.g. Neon Club in Parlor).
    public func grants(_ benefit: SuiteBenefit) -> Bool {
        guard let current, current.isActive(at: clock()) else { return false }
        return benefit.isGranted(by: current.tier)
    }

    // Deliberately no join/guest API: multiplayer checks happen only when the STARTER creates a game
    // (`isUnlocked`/`grants`); invited players always join free and never call into the suite.

    /// The one call apps make: their own unlock OR the suite.
    public func isUnlocked(for app: SuiteAppEntitlement) async -> Bool {
        if SuiteCatalog.isForeverFree(app.appID) { return true } // never gated at all
        if covers(bundleID: app.appID) { return true }
        return await app.hasOwnEntitlement()
    }

    /// Paywall hint: the stored entitlement is near its end and not renewed in this app.
    public func shouldSuggestRefresh() -> Bool { current?.needsRefreshHint(at: clock()) ?? false }
}
