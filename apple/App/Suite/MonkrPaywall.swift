#if canImport(MillerSuite)
import SwiftUI
import MillerSuite

// The one place Monkr asks for money: its own monthly, yearly and lifetime, then Miller Suite and Ultimate, on the shared showcase
// paywall. Buying stays in MillerSuite's `SuitePaywallModel`; what is unlocked stays in `MonkrSuite` and `Entitlements`.

@MainActor
struct MonkrPaywallSheet: View {
    /// A product to open on. Every Monkr plan unlocks every extra, so a locked option opens on the yearly plan like everything else.
    var focus: String? = nil
    @State private var store = MonkrPlans.store()

    var body: some View {
        SuiteShowcaseView(store: store, content: .monkr(), style: .monkr, focus: focus ?? CaptureMode.planID)
            .task { await MonkrSuite.shared.refresh() }
            // Re-read the Suite and Monkr's own entitlement after any purchase or restore made in the sheet.
            .onDisappear { Task { await MonkrSuite.shared.refresh() } }
    }
}

enum MonkrPlans {
    /// Everything Monkr sells, in the order the screen shows it.
    static var productIDs: [String] { MonkrProducts.ownIDs + StoreKitSuiteSource.productIDs(bundleID: MonkrProducts.bundleID, family: .utility) }

    /// The app's purchases as the paywall needs them, with what the person already has marked as theirs.
    @MainActor static func store() -> SuiteModelShowcaseStore {
        let model = SuitePaywallModel(bundleID: MonkrProducts.bundleID, family: .utility, lifetimeProductID: MonkrProducts.lifetimeID,
                                      ownSubscriptionIDs: MonkrProducts.subscriptionIDs, ownName: "Monkr")
        model.onPurchased = { await MonkrSuite.shared.refresh() }
        return SuiteModelShowcaseStore(model: model) { _, tier in
            owns(tier, isPro: Entitlements.shared.isPro, held: MonkrSuite.shared.heldTier)
        }
    }

    /// Whether a plan of `tier` (nil: Monkr's own) gives this person nothing new.
    static func owns(_ tier: SuiteTier?, isPro: Bool, held: SuiteTier?) -> Bool {
        switch tier {
        case nil: isPro                                       // any purchase unlocks all of Monkr
        case .suite: held == .suite || held == .ultimate
        case .playerWon: held == .playerWon || held == .ultimate
        case .ultimate: held == .ultimate                     // someone with only the Suite can still move up
        }
    }
}
#endif
