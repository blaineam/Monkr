import SwiftUI
#if canImport(MillerSuite)
import MillerSuite
#endif

/// Shows the optional plans on its own, rarely, to someone who uses Monkr a lot and has bought nothing. The rule itself (how much use, how
/// rarely, never to a buyer, never near a review request) is MillerSuite's SuiteOffer. A finished export is what counts; closing
/// the export sheet is the calm moment.
/// In the open-source build, which sells nothing here, every call does nothing.
@MainActor
enum PlansOffer {
    #if canImport(MillerSuite)
    static let center = makeCenter()

    private static func makeCenter() -> SuiteOfferCenter {
        let center = SuiteOfferCenter(
            policy: SuiteOfferPolicy(appID: MonkrSuiteConfig.bundleID, rules: .utility),
            productIDs: [MonkrProducts.lifetimeID] + MonkrProducts.subscriptionIDs + StoreKitSuiteSource.productIDs(bundleID: MonkrSuiteConfig.bundleID, family: .utility),
            // On iPhone the inspector is itself a sheet that is always up, so the usual "nothing over the window" never holds.
            screenIsClear: {
                #if os(iOS)
                SuiteScreen.isFront
                #else
                SuiteScreen.isClear
                #endif
            },
            ownership: {
                await MonkrSuite.shared.refresh()
                return await .check(alreadyPaid: Entitlements.shared.isPro)
            })
        #if DEBUG
        center.isEnabled = UserDefaults.standard.string(forKey: "MonkrScreenshotScene") == nil
        #endif
        return center
    }
    #endif

    static func finishedSomething() {
        #if canImport(MillerSuite)
        center.finishedSomething()
        #endif
    }
    static func calmMoment() {
        #if canImport(MillerSuite)
        center.calmMoment()
        #endif
    }
    static func startedSomething() {
        #if canImport(MillerSuite)
        center.startedSomething()
        #endif
    }
    /// A tap opened the plans.
    static func plansOpened() {
        #if canImport(MillerSuite)
        center.plansOpened()
        #endif
    }
}

extension View {
    /// Apply once, on the root of a window.
    @ViewBuilder func plansOffer() -> some View {
        #if canImport(MillerSuite)
        suiteOffer(PlansOffer.center) { MonkrPaywallSheet() }
        #else
        self
        #endif
    }
}

#if canImport(MillerSuite)
/// The always-there way to the plans: "Plans" in the app menu on the Mac and iPad, and in the editor's More menu on iPhone and iPad.
struct PlansCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .appSettings) { Button(SuiteDiscoveryCopy.plans() + "\u{2026}") { PlansOffer.center.open() } }
    }
}
#endif
