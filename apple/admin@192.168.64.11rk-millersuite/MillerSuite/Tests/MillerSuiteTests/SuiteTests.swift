import Testing
import Foundation
@testable import MillerSuite

@Suite struct ModelTests {
    @Test func productIDsRoundTripAndRejectJunk() {
        let id = SuiteProductID(bundleID: "org.example.ExampleUtil", tier: .playerWon, period: .monthly)
        #expect(id.string == "org.example.ExampleUtil.suite.playerwon.monthly")
        #expect(SuiteProductID.parse(id.string) == id)
        for bad in ["org.example.ExampleUtil.pro", "suite.suite.monthly", ".suite.suite.monthly", "a.b.suite.lifetime.yearly", "a.b.suite.suite.weekly", "a..suite.suite.yearly"] {
            #expect(SuiteProductID.parse(bad) == nil, "\(bad)")
        }
    }

    @Test func tiersCoverTheRightFamilies() {
        #expect(SuiteTier.suite.covers(.utility) && !SuiteTier.suite.covers(.game))
        #expect(SuiteTier.playerWon.covers(.game) && !SuiteTier.playerWon.covers(.utility))
        #expect(SuiteTier.ultimate.covers(.utility) && SuiteTier.ultimate.covers(.game))
        for t in SuiteTier.allCases { #expect(!t.covers(.excluded)) }
        #expect(SuiteTier.ultimate > SuiteTier.playerWon)
        #expect(SuiteTier.playerWon > SuiteTier.suite)
    }

    @Test func scriptureAloneIsNeverCoveredOrSold() {
        let c = SuiteCatalog(families: ["org.example.ScriptureAlone": .utility, "org.example.ExampleUtil": .utility])
        #expect(c.family(of: "org.example.ScriptureAlone") == .excluded)
        #expect(c.family(of: "org.example.scripture-alone.watch") == .excluded)
        #expect(!c.sellingBundleIDs.contains("org.example.ScriptureAlone"))
        #expect(SuiteProductID.sellable(in: .excluded).isEmpty)
        #expect(SuiteProductID.sellable(in: .utility) == [.suite, .ultimate])
        #expect(SuiteProductID.sellable(in: .game) == [.playerWon, .ultimate])
    }

    @Test func registryJSONBuildsTheCatalog() throws {
        let json = #"{"games":["org.example.Game-One"],"utilities":["org.example.Util","org.example.Scripture-Alone"]}"#
        let c = try SuiteCatalog(registryJSON: Data(json.utf8))
        #expect(c.sellingBundleIDs == ["org.example.Game-One", "org.example.Util"])
        #expect(c.family(of: "org.example.Util") == .utility)
        #expect(c.family(of: "org.example.Game-One") == .game)
        #expect(c.family(of: "org.example.Other") == nil)
        let g = SuiteProductID(bundleID: "org.example.Game-One", tier: .playerWon, period: .yearly)
        #expect(g.string == "org.example.Game_One.suite.playerwon.yearly") // ASC forbids hyphens in product ids
        #expect(SuiteProductID.parse(g.string)?.belongs(to: "org.example.Game-One") == true)
        #expect(SuiteProductID.parse(g.string)?.belongs(to: "org.example.Util") == false)
    }

    @Test func graceFollowsRenewalIntent() {
        func e(renews: Bool, grace: Date? = nil) -> SuiteEntitlement {
            SuiteEntitlement(tier: .suite, productID: "p", sourceBundleID: "b", originalTransactionID: "1", expiresAt: t0, willAutoRenew: renews, graceExpiresAt: grace, environment: .production, transactionJWS: "x")
        }
        #expect(e(renews: false).isActive(at: t0.addingTimeInterval(-1)))
        #expect(!e(renews: false).isActive(at: t0))
        #expect(e(renews: true).isActive(at: t0.addingTimeInterval(15 * day)))
        #expect(!e(renews: true).isActive(at: t0.addingTimeInterval(16 * day)))
        #expect(e(renews: false, grace: t0.addingTimeInterval(5 * day)).isActive(at: t0.addingTimeInterval(4 * day)))
        #expect(e(renews: true).needsRefreshHint(at: t0.addingTimeInterval(-2 * day)))
        #expect(!e(renews: true).needsRefreshHint(at: t0.addingTimeInterval(-10 * day)))
    }

    @Test func betterPrefersLaterEndThenHigherTier() {
        func e(_ tier: SuiteTier, _ end: TimeInterval) -> SuiteEntitlement {
            SuiteEntitlement(tier: tier, productID: "p", sourceBundleID: "b", originalTransactionID: "1", expiresAt: t0.addingTimeInterval(end), willAutoRenew: false, environment: .production, transactionJWS: "x")
        }
        #expect(e(.suite, 10).isBetter(than: e(.ultimate, 5)))
        #expect(e(.ultimate, 5).isBetter(than: e(.suite, 5)))
        #expect(!e(.suite, 5).isBetter(than: e(.suite, 5)))
    }

    @Test func codecRoundTrips() throws {
        let e = SuiteEntitlement(tier: .ultimate, productID: "p", sourceBundleID: "b", originalTransactionID: "9", expiresAt: t0, willAutoRenew: true, graceExpiresAt: t0, environment: .sandbox, transactionJWS: "a.b.c", renewalJWS: "d.e.f")
        #expect(try SuiteEntitlement.decode(e.encoded()) == e)
    }
}

@Suite struct VerifierTests {
    let s = Signer()
    let now = t0

    @Test func acceptsAGoodTransactionAndDerivesFields() throws {
        let tx = s.transaction(tier: "ultimate", expires: now.addingTimeInterval(30 * day))
        let e = try s.verifier().verify(transactionJWS: tx, renewalJWS: s.renewal(renews: true), at: now)
        #expect(e.tier == .ultimate && e.willAutoRenew && e.sourceBundleID == "org.example.ExampleUtil" && e.originalTransactionID == "1000")
        #expect(e.expiresAt == now.addingTimeInterval(30 * day))
    }

    @Test func rejectsForgeriesAndWrongAudiences() {
        let v = s.verifier()
        let exp = now.addingTimeInterval(30 * day)
        let attacker = Signer()
        #expect(throws: SuiteError.badSignature) { try v.verify(transactionJWS: attacker.transaction(expires: exp), renewalJWS: nil, at: now) }
        #expect(throws: SuiteError.untrustedChain) {
            try SuiteVerifier(trust: DistrustTrust(), allowedBundleIDs: ["org.example.ExampleUtil"]).verify(transactionJWS: s.transaction(expires: exp), renewalJWS: nil, at: now)
        }
        #expect(throws: SuiteError.unsupportedAlgorithm) { try v.verify(transactionJWS: s.jws(["bundleId": "x"], alg: "none"), renewalJWS: nil, at: now) }
        #expect(throws: SuiteError.malformed) { try v.verify(transactionJWS: "not.a.jws!", renewalJWS: nil, at: now) }
        #expect(throws: SuiteError.wrongBundle("com.evil.app")) { try v.verify(transactionJWS: s.transaction(bundle: "com.evil.app", expires: exp), renewalJWS: nil, at: now) }
        #expect(throws: SuiteError.notASuiteProduct("org.example.ExampleUtil.pro")) {
            try v.verify(transactionJWS: s.transaction(product: "org.example.ExampleUtil.pro", expires: exp), renewalJWS: nil, at: now)
        }
        #expect(throws: SuiteError.notASuiteProduct("org.example.Blip.suite.suite.yearly")) { // product of another app than the signed bundle
            try v.verify(transactionJWS: s.transaction(product: "org.example.Blip.suite.suite.yearly", expires: exp), renewalJWS: nil, at: now)
        }
        #expect(throws: SuiteError.revoked) { try v.verify(transactionJWS: s.transaction(expires: exp, revoked: now), renewalJWS: nil, at: now) }
    }

    @Test func scriptureAloneBundleIsRefusedEvenIfAllowed() {
        let v = s.verifier(bundles: ["org.example.ScriptureAlone"])
        #expect(throws: SuiteError.wrongBundle("org.example.ScriptureAlone")) {
            try v.verify(transactionJWS: s.transaction(bundle: "org.example.ScriptureAlone", expires: now.addingTimeInterval(day)), renewalJWS: nil, at: now)
        }
    }

    @Test func hyphenatedBundleIdsVerifyThroughTheirUnderscoreProductId() throws {
        let tx = s.transaction(bundle: "org.example.Game-One", product: "org.example.Game_One.suite.playerwon.yearly", tier: "playerwon", expires: now.addingTimeInterval(day))
        let v = s.verifier(bundles: ["org.example.Game-One"])
        #expect(try v.verify(transactionJWS: tx, renewalJWS: nil, at: now).tier == .playerWon)
    }

    @Test func sandboxOnlyWhereAccepted() throws {
        let tx = s.transaction(expires: now.addingTimeInterval(day), env: "Sandbox")
        #expect(throws: SuiteError.wrongEnvironment("Sandbox")) { try s.verifier().verify(transactionJWS: tx, renewalJWS: nil, at: now) }
        #expect(try s.verifier(envs: [.production, .sandbox]).verify(transactionJWS: tx, renewalJWS: nil, at: now).environment == .sandbox)
    }

    @Test func expiryAndGraceAreEnforced() throws {
        let tx = s.transaction(expires: now.addingTimeInterval(-2 * day))
        #expect(throws: SuiteError.expired) { try s.verifier().verify(transactionJWS: tx, renewalJWS: nil, at: now) }
        #expect(throws: SuiteError.expired) { try s.verifier().verify(transactionJWS: tx, renewalJWS: s.renewal(renews: false), at: now) }
        #expect(try s.verifier().verify(transactionJWS: tx, renewalJWS: s.renewal(renews: true), at: now).willAutoRenew)
    }

    @Test func renewalMustBelongToTheSameSubscription() {
        let tx = s.transaction(expires: now.addingTimeInterval(day))
        #expect(throws: SuiteError.renewalMismatch) { try s.verifier().verify(transactionJWS: tx, renewalJWS: s.renewal(original: "999", renews: true), at: now) }
    }
}

@Suite struct AccessTests {
    let s = Signer()
    let now = t0
    func access(own: [SuiteJWSPair] = [], stores: [SuiteEntitlementStore]) -> SuiteAccess {
        SuiteAccess(verifier: s.verifier(), stores: stores, own: StubOwn(pairs: own), catalog: testCatalog, clock: { t0 })
    }
    func pair(_ tier: String, days: Double = 30, original: String = "1000", bundle: String = "org.example.ExampleUtil") -> SuiteJWSPair {
        SuiteJWSPair(transaction: s.transaction(bundle: bundle, tier: tier, original: original, expires: now.addingTimeInterval(days * day)), renewal: s.renewal(original: original, renews: true))
    }
    func entitlement(_ p: SuiteJWSPair) throws -> SuiteEntitlement {
        try s.verifier().verify(transactionJWS: p.transaction, renewalJWS: p.renewal, at: now)
    }

    @Test func purchaseInOneAppReachesEveryStore() async throws {
        let kc = InMemoryEntitlementStore(name: "kc"), ck = InMemoryEntitlementStore(name: "ck")
        let a = access(own: [pair("suite")], stores: [kc, ck])
        #expect(await a.refresh()?.tier == .suite)
        #expect(try await kc.load()?.tier == .suite)
        #expect(try await ck.load()?.tier == .suite)
    }

    @Test func anotherAppReadsTheSharedEntitlementWithoutItsOwnPurchase() async throws {
        let shared = InMemoryEntitlementStore(value: try entitlement(pair("suite")))
        let b = SuiteAccess(verifier: s.verifier(), stores: [shared], own: nil, catalog: testCatalog, clock: { t0 })
        await b.refresh()
        #expect(await b.covers(bundleID: "org.example.Blip"))
        #expect(await b.isUnlocked(for: StubApp(appID: "org.example.Blip")))
        #expect(await !b.covers(bundleID: "org.example.parlor")) // Suite does not cover games
        #expect(await !b.covers(bundleID: "com.unknown.app"))
    }

    @Test func aForgedStoredEntitlementIsDroppedNotTrusted() async throws {
        let attacker = Signer()
        let forged = try SuiteVerifier(trust: attacker.trust, allowedBundleIDs: ["org.example.ExampleUtil"])
            .verify(transactionJWS: attacker.transaction(tier: "ultimate", expires: now.addingTimeInterval(365 * day)), renewalJWS: nil, at: now)
        let store = InMemoryEntitlementStore(value: forged)
        let a = access(stores: [store])
        #expect(await a.refresh() == nil)
        #expect(await !a.isUnlocked(for: StubApp(appID: "org.example.ExampleUtil")))
        #expect(await a.lastErrors.contains { $0.contains("badSignature") })
    }

    @Test func bestEntitlementWinsAndOlderStoresAreUpdated() async throws {
        let old = InMemoryEntitlementStore(value: try entitlement(pair("suite", days: 5)))
        let a = access(own: [pair("ultimate", days: 60, original: "2000")], stores: [old])
        #expect(await a.refresh()?.tier == .ultimate)
        #expect(try await old.load()?.originalTransactionID == "2000")
        #expect(await a.covers(bundleID: "org.example.parlor")) // Ultimate covers games
    }

    @Test func ownEntitlementStillUnlocksAndForeverFreeIsNeverGated() async {
        let a = access(stores: [InMemoryEntitlementStore()])
        await a.refresh()
        #expect(await !a.isUnlocked(for: StubApp(appID: "org.example.ExampleUtil")))
        #expect(await a.isUnlocked(for: StubApp(appID: "org.example.ExampleUtil", own: true)))
        #expect(await a.isUnlocked(for: StubApp(appID: "org.example.ScriptureAlone")))
    }

    @Test func aFailingStoreDoesNotBreakTheRest() async throws {
        struct Broken: SuiteEntitlementStore {
            let name = "broken"
            func load() async throws -> SuiteEntitlement? { throw SuiteError.store("down") }
            func save(_ e: SuiteEntitlement) async throws { throw SuiteError.store("down") }
            func clear() async throws {}
        }
        let ok = InMemoryEntitlementStore()
        let a = access(own: [pair("suite")], stores: [Broken(), ok])
        #expect(await a.refresh() != nil)
        #expect(try await ok.load() != nil)
        #expect(await a.lastErrors.count >= 2)
    }

    @Test func expiredEntitlementsLapseOffline() async throws {
        let stored = try entitlement(pair("suite", days: 1))
        let later = SuiteAccess(verifier: s.verifier(), stores: [InMemoryEntitlementStore(value: stored)], own: nil, catalog: testCatalog, clock: { t0.addingTimeInterval(40 * day) })
        #expect(await later.refresh() == nil)
    }

    @Test func neonClubBenefitFollowsTier() async throws {
        let ult = access(own: [pair("ultimate")], stores: [InMemoryEntitlementStore()]); await ult.refresh()
        #expect(await ult.grants(.neonClub))
        let util = access(own: [pair("suite")], stores: [InMemoryEntitlementStore()]); await util.refresh()
        #expect(await !util.grants(.neonClub))
        #expect(await !access(stores: [InMemoryEntitlementStore()]).grants(.neonClub))
    }

    @Test func refreshHintAppearsNearTheEnd() async throws {
        let a = access(own: [pair("suite", days: 2)], stores: [InMemoryEntitlementStore()])
        await a.refresh()
        #expect(await a.shouldSuggestRefresh())
    }
}

@Suite struct LinkTests {
    struct Echo: SuiteTransport {
        func post(path: String, json: [String: String]) async throws -> Data {
            #expect(path == "/suite/link"); #expect(json.keys.sorted() == ["jws"])
            return Data(#"{"code":"K7QM-2XPD","ttl":600}"#.utf8)
        }
    }
    func e(_ tier: SuiteTier) -> SuiteEntitlement {
        SuiteEntitlement(tier: tier, productID: "p", sourceBundleID: "b", originalTransactionID: "1", expiresAt: t0, willAutoRenew: true, environment: .production, transactionJWS: "a.b.c")
    }
    @Test func onlyUltimateCanLinkAndOnlyTheJWSIsSent() async throws {
        let c = SuiteLinkClient(transport: Echo())
        #expect(try await c.startLink(for: e(.ultimate)) == LinkCode(code: "K7QM-2XPD", expiresInSeconds: 600))
        await #expect(throws: SuiteError.self) { try await c.startLink(for: e(.suite)) }
    }
    @Test func supportNoteIsPresent() {
        #expect(SuiteCopy.supportNote.contains("completely optional") && SuiteCopy.supportNote.contains("24 apps"))
    }

    @Test func grandfatherByOriginalPurchase() {
        let cut = SuiteGrandfather.Cutoff(firstFreeBuild: 40, firstFreeMacVersion: "2.10")
        func g(_ v: String?, _ env: SuiteGrandfather.Environment = .production, mac: Bool = false) -> Bool {
            SuiteGrandfather.isGrandfathered(originalAppVersion: v, environment: env, onMac: mac, cutoff: cut)
        }
        #expect(g("39")); #expect(!g("40")); #expect(!g("41")); #expect(!g(nil)); #expect(!g("abc"))
        #expect(!g("1", .sandbox)); #expect(!g("1", .xcode))
        #expect(g("2.9", mac: true)); #expect(!g("2.10", mac: true)); #expect(!g("2.11", mac: true))
        #expect(!SuiteGrandfather.isGrandfathered(originalAppVersion: "1", environment: .production, onMac: false, cutoff: .init()))
    }

    @Test func themesRefuseYellowGoldAmber() {
        #expect(SuiteTheme.neutralDark.forbiddenColors.isEmpty)
        #expect(SuiteTheme.neutralLight.forbiddenColors.isEmpty)
        for bad in ["#FFD60A", "#FFC107", "#E5B800", "#FFBF00", "#F5A623", "#D4AF37"] {
            var t = SuiteTheme.neutralDark; t.accent = [bad]
            #expect(t.forbiddenColors == [bad], "\(bad)")
        }
        for ok in ["#4F7CFF", "#FF3B30", "#34C759", "#7A5CFF", "#222222", "#F4F6FF"] {
            var t = SuiteTheme.neutralDark; t.accent = [ok]
            #expect(t.forbiddenColors.isEmpty, "\(ok)")
        }
    }

    @Test func savingsComeFromRealPrices() {
        #expect(suiteSavingsPercent(monthly: Decimal(string: "5.99")!, yearly: Decimal(string: "49.99")!) == 30)
        #expect(suiteSavingsPercent(monthly: Decimal(string: "9.99")!, yearly: Decimal(string: "79.99")!) == 33)
        #expect(suiteSavingsPercent(monthly: 5, yearly: 60) == nil)
        #expect(suiteSavingsPercent(monthly: 0, yearly: 10) == nil)
    }
}
