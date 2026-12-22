#if canImport(MillerSuite)
import Foundation
import SwiftUI
import StoreKit
import Security
import CryptoKit
import MillerSuite
import MonkrKit

// The Miller Suite layer. Built only when the MillerSuite package is linked (see project.suite.yml), so the
// open-source build is the free tier and carries no private registry, certificate or product ids.
//
// Entitled means ANY of: Monkr's own subscription, Monkr's own lifetime unlock, or a Miller Suite / Ultimate
// subscription that covers Monkr. There is no grandfathering (the native app has never been sold before).
// Nothing paid is ever needed for the free tier (see ExportPolicy). Ids are in MonkrProducts; prices are StoreKit's.

enum MonkrSuiteConfig {
    static let bundleID = MonkrProducts.bundleID
    static let keychainGroup = "com.blainemiller.suite.entitlement"
    static let keychainService = "suite"
    static let cloudContainer = "iCloud.com.blainemiller.suite"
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

@MainActor
final class MonkrSuite {
    static let shared = MonkrSuite()
    private let access: SuiteAccess
    private var refreshTask: Task<Void, Never>?
    private var updatesTask: Task<Void, Never>?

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
        let environments = Self.acceptedEnvironments()
        let verifier = SuiteVerifier(trust: trust, allowedBundleIDs: catalog.sellingBundleIDs.union([MonkrSuiteConfig.bundleID]),
                                     acceptedEnvironments: environments)
        let keychain = KeychainEntitlementStore(accessGroup: Self.keychainAccessGroup(), service: MonkrSuiteConfig.keychainService)
        // CKContainer traps when the container is not provisioned for the running build (a test host, an ad hoc or
        // unsigned build, the simulator), so CloudKit is only touched when this binary carries the entitlement.
        let stores: [SuiteEntitlementStore] = Self.cloudKitProvisioned()
            ? [keychain, CloudKitEntitlementStore(containerID: MonkrSuiteConfig.cloudContainer)]
            : [keychain]
        access = SuiteAccess(verifier: verifier, stores: stores, own: StoreKitSuiteSource(bundleID: MonkrSuiteConfig.bundleID), catalog: catalog)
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
        _ = await access.refresh()
        var pro = await access.isUnlocked(for: MonkrOwnEntitlement())
        if !pro && Entitlements.shared.isPro, (try? await AppTransaction.shared) == nil {
            pro = true   // offline and unreadable: keep what we knew rather than lock out someone who paid
        }
        Entitlements.shared.apply(isPro: pro)
    }

    /// Production receipts always count. Debug and Xcode builds also accept sandbox and Xcode-test receipts, and so do
    /// TestFlight and App Review builds (they carry a sandbox receipt), so a tester or reviewer can buy and unlock.
    nonisolated static func acceptedEnvironments() -> Set<SuiteEnvironment> {
        #if DEBUG
        return [.production, .sandbox, .xcode]
        #else
        // KVC: the typed property is deprecated and warnings are errors.
        let sandbox = (Bundle.main.value(forKey: "appStoreReceiptURL") as? URL)?.lastPathComponent == "sandboxReceipt"
        return sandbox ? [.production, .sandbox] : [.production]
        #endif
    }

    /// True only when the running binary was signed with the Suite's iCloud container.
    static func cloudKitProvisioned() -> Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil) as? [String]
        else { return false }
        return value.contains(MonkrSuiteConfig.cloudContainer)
        #elseif targetEnvironment(simulator)
        return false
        #else
        return true   // device builds are always signed with their provisioning profile's entitlements
        #endif
    }

    /// The shared keychain group needs the team prefix, read from the app's own default group via one probe item.
    private static func keychainAccessGroup() -> String? {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "MonkrSuitePrefixProbe", kSecAttrAccount as String: "probe"]
        var query = base; query[kSecReturnAttributes as String] = true
        var out: CFTypeRef?
        var status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound {
            var add = base
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            add[kSecReturnAttributes as String] = true
            status = SecItemAdd(add as CFDictionary, &out)
        }
        guard status == errSecSuccess, let attrs = out as? [String: Any],
              let group = attrs[kSecAttrAccessGroup as String] as? String,
              let team = group.split(separator: ".").first, !team.isEmpty else { return nil }
        return "\(team).\(MonkrSuiteConfig.keychainGroup)"
    }
}

// MARK: - Paywall

enum MonkrPaywall {
    /// Taken from the icon: deep indigo ground, violet accent. Every colour sits outside hue 32-68 (no yellow, gold or amber).
    static let theme = SuiteTheme(
        background: ["#0F0A2A", "#2A1766"], surface: "#1E1450", surfaceStroke: "#43308F",
        accent: ["#B28CFF", "#7C4DFF"], textPrimary: "#F4F0FF", textSecondary: "#B5A9E0", onAccent: "#12062E",
        cornerRadius: 16, surfaceStyle: .glass, motion: .full, haptics: true, titleDesign: .rounded, bodyDesign: .standard)

    @MainActor static var content: SuitePaywallContent {
        func f(_ feature: ProFeature, _ detail: String, _ symbol: String) -> SuitePaywallContent.Feature {
            .init(title: feature.title.prefix(1).uppercased() + feature.title.dropFirst(), detail: detail, symbol: symbol)
        }
        return SuitePaywallContent(
            appName: "Monkr",
            headline: String(localized: "Monkr, with every export switched on"),
            covers: String(localized: "Included in Ultimate and Miller Suite"),
            features: [
                f(.device3D, String(localized: "Turn a true 3D phone to any angle, front or back, in pictures and video."), "rotate.3d"),
                f(.highResStills, String(localized: "Export images at 3x and above, or beyond 4096 px."), "photo.badge.plus"),
                f(.video4K, String(localized: "Render video up to 4K, encoded on the hardware encoder."), "4k.tv"),
                f(.video60fps, String(localized: "Smooth 60 fps motion for demos and trailers."), "speedometer"),
                f(.hevcVideo, String(localized: "Smaller files at the same quality with HEVC."), "film"),
                f(.alphaVideo, String(localized: "Video with a transparent background for editing apps."), "square.stack.3d.up"),
                f(.sequences, String(localized: "Chain animations into one clip."), "point.topleft.down.to.point.bottomright.curvepath"),
            ],
            hero: AnyViewBox(MonkrPaywallHero()),
            termsURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"),
            privacyURL: MonkrSuiteConfig.privacyURL)
    }
}

struct MonkrPaywallHero: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                RadialGradient(colors: [Color(red: 0.22, green: 0.84, blue: 0.88).opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: s * 0.7)
                Image(systemName: "iphone").font(.system(size: s * 0.62, weight: .thin)).foregroundStyle(.white.opacity(0.55)).rotationEffect(.degrees(12)).offset(x: -s * 0.2)
                Image(systemName: "iphone").font(.system(size: s * 0.74, weight: .light)).foregroundStyle(.white).rotationEffect(.degrees(-8)).offset(x: s * 0.12)
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }
}

@MainActor
struct MonkrPaywallSheet: View {
    @State private var model = SuitePaywallModel(bundleID: MonkrSuiteConfig.bundleID, family: .utility,
                                                 lifetimeProductID: MonkrProducts.lifetimeID,
                                                 ownSubscriptionIDs: MonkrProducts.subscriptionIDs, ownName: "Monkr")
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SuitePaywallView(model: model, content: MonkrPaywall.content, theme: MonkrPaywall.theme)
            // Re-read the Suite and Monkr's own entitlement after any purchase or restore made in the sheet.
            .onDisappear { Task { await MonkrSuite.shared.refresh() } }
            #if os(macOS)
            .frame(width: 680, height: 760)
            #endif
            .task {
                model.onPurchased = {
                    await MonkrSuite.shared.refresh()
                    if Entitlements.shared.isPro { dismiss() }
                }
            }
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
            Text(SuiteCopy.supportNote).font(.footnote).foregroundStyle(.secondary)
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
