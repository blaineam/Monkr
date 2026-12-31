#if canImport(MillerSuite)
import Foundation
import SwiftUI
import StoreKit
import CryptoKit
import MillerSuite
import os

// The Miller Suite layer. Built only when the MillerSuite package is linked (see project.suite.yml), so the
// open-source build is the free tier and carries no private registry, certificate or product ids.
//
// Entitled means ANY of: Monkr's own subscription, Monkr's own lifetime unlock, or a Miller Suite / Ultimate
// subscription that covers Monkr. There is no grandfathering (the native app has never been sold before).
// Nothing paid is ever needed for the free tier (see ExportPolicy). Ids are in MonkrProducts; prices are StoreKit's.

enum MonkrSuiteConfig {
    static let bundleID = MonkrProducts.bundleID
    static let manageSubscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!
    static let privacyURL = URL(string: "https://wemiller.com/privacy/")!
}

/// What Monkr contributes beyond the Suite: its own lifetime unlock or its own subscription.
struct MonkrOwnEntitlement: SuiteAppEntitlement {
    var appID: String { MonkrSuiteConfig.bundleID }
    var ownProductIDs: [String] { MonkrProducts.ownIDs }

    func hasOwnEntitlement() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result, MonkrProducts.ownIDs.contains(tx.productID), tx.revocationDate == nil else { continue }
            return true
        }
        return false
    }
}

/// Refuses every chain. Used when the bundled Apple root is missing, so nothing is trusted by accident.
private struct MonkrDenyAllTrust: SuiteTrust {
    func leafKey(chain: [Data], at date: Date) throws -> P256.Signing.PublicKey { throw SuiteError.untrustedChain }
}

@MainActor @Observable
final class MonkrSuite {
    static let shared = MonkrSuite()
    /// The Miller Suite, Player Won or Ultimate plan this person holds, bought here or in another app. The paywall leaves out what it covers.
    private(set) var heldTier: SuiteTier?
    @ObservationIgnored private let access: SuiteAccess
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    private init() {
        let trust: SuiteTrust
        if let url = Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer"), let der = try? Data(contentsOf: url) {
            trust = AppleChainTrust(rootCertificateDER: der)
        } else {
            trust = MonkrDenyAllTrust()
        }
        let catalog: SuiteCatalog
        if let url = Bundle.main.url(forResource: "MillerSuiteRegistry", withExtension: "json"),
           let data = try? Data(contentsOf: url), let loaded = try? SuiteCatalog(registryJSON: data) {
            catalog = loaded
        } else {
            catalog = SuiteCatalog()   // registry absent: the Suite covers nothing, the free tier is unaffected
        }
        access = Self.makeAccess(catalog: catalog, trust: trust)
    }

    /// MillerSuite picks the shared keychain groups, the iCloud container and the environments (TestFlight and App Review purchases count, an
    /// App Store install takes real ones only). They come from `MillerSuiteIdentifier` and `MillerSuiteCloudKit` in MonkrSuite-Info.plist,
    /// which go with MonkrSuite.entitlements: only project.suite.yml uses either.
    private static func makeAccess(catalog: SuiteCatalog, trust: SuiteTrust) -> SuiteAccess {
        // Tests and capture runs never touch the shared keychain or iCloud.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || CaptureMode.isOn {
            let verifier = SuiteVerifier.forThisBuild(trust: trust, allowedBundleIDs: catalog.sellingBundleIDs.union([MonkrSuiteConfig.bundleID]))
            return SuiteAccess(verifier: verifier, stores: [], own: StoreKitSuiteSource(bundleID: MonkrSuiteConfig.bundleID), catalog: catalog)
        }
        #if DEBUG
        for problem in SuiteSharing.configurationProblems() {
            Logger(subsystem: MonkrSuiteConfig.bundleID, category: "suite").warning("\(problem, privacy: .public)")
        }
        #endif
        return .standard(bundleID: MonkrSuiteConfig.bundleID, catalog: catalog, trust: trust)
    }

    /// Call at launch: installs the paywall, listens for purchases and reads the entitlement.
    func start() {
        Entitlements.shared.makePaywall = { AnyView(MonkrPaywallSheet()) }
        if updatesTask == nil {
            updatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let tx) = update { await tx.finish() }
                    await self?.refresh()
                }
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        if let refreshTask { await refreshTask.value; return }
        let task = Task { await self.performRefresh() }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    private func performRefresh() async {
        heldTier = await access.refresh()?.tier
        var pro = await access.isUnlocked(for: MonkrOwnEntitlement())
        if !pro && Entitlements.shared.isPro, (try? await AppTransaction.shared) == nil {
            pro = true   // offline and unreadable: keep what we knew rather than lock out someone who paid
        }
        Entitlements.shared.apply(isPro: pro)
    }
}

/// Inspector section "Miller Suite": status when entitled, otherwise the optional upgrade and the support note.
struct MonkrSuiteSection: View {
    @State private var showing = false
    @State private var entitlements = Entitlements.shared

    var body: some View {
        Section("Miller Suite") {
            if entitlements.isPro {
                Label("Every Monkr export option is unlocked.", systemImage: "checkmark.seal.fill")
                Link(destination: MonkrSuiteConfig.manageSubscriptionsURL) { Label("Manage subscription", systemImage: "creditcard") }
            } else {
                Button("See optional upgrade options") { showing = true }
            }
            Text(SupportNote.text).font(.footnote).foregroundStyle(.secondary)
        }
        .sheet(isPresented: $showing) { MonkrPaywallSheet() }
        .onChange(of: showing) { _, open in if open { PlansOffer.plansOpened() } }
        .task {
            MonkrSuite.shared.start()   // idempotent: installs the paywall for the export sheet's upgrade button
            await MonkrSuite.shared.refresh()
        }
    }
}
#endif
