import MillerSuite
import MonkrKit
import StoreKit
import StoreKitTest
import SwiftUI
import XCTest
@testable import Monkr

/// The paid layer of the Suite build (project.suite.yml): what is for sale, who already has it, and where a plan is shared.
@MainActor
final class MonkrPlansTests: XCTestCase {
    private static let bundle = "com.blainemiller.Monkr"
    private static let own = ["\(bundle).pro.monthly", "\(bundle).pro.yearly", "\(bundle).lifetime"]
    private static let suite = ["\(bundle).suite.suite.monthly", "\(bundle).suite.suite.yearly"]
    private static let ultimate = ["\(bundle).suite.ultimate.monthly", "\(bundle).suite.ultimate.yearly", "\(bundle).suite.ultimate.lifetime"]
    private static var all: Set<String> { Set(own + suite + ultimate) }

    // MARK: Sharing

    func testTheBuildSharesPlansInTheStandardPlaces() {
        XCTAssertEqual(SuiteSharing.identifiers?.base, "com.blainemiller.suite", "MillerSuiteIdentifier is missing from Info.plist")
        XCTAssertEqual(SuiteSharing.cloudContainer, "iCloud.com.blainemiller.suite")
        // Goes with the iCloud entitlement in MonkrSuite.entitlements, or MillerSuite leaves iCloud off.
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: SuiteSharing.cloudInfoKey) as? Bool, true)
    }

    func testAStoreBuildTakesTestPurchasesOnlyWhereAppleInstalledIt() {
        XCTAssertEqual(SuiteEnvironment.accepted(isDebug: false, receiptFileName: "receipt", install: .production), [.production])
        XCTAssertEqual(SuiteEnvironment.accepted(isDebug: false, receiptFileName: "sandboxReceipt"), [.production, .sandbox])
        XCTAssertEqual(SuiteEnvironment.accepted(isDebug: false, receiptFileName: "receipt", install: .sandbox), [.production, .sandbox], "a Mac TestFlight or App Review install")
    }

    func testTheBundledRegistryCoversMonkrAsAUtility() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "MillerSuiteRegistry", withExtension: "json"))
        XCTAssertEqual(try SuiteCatalog(registryJSON: Data(contentsOf: url)).family(of: Self.bundle), .utility)
    }

    // MARK: What is on the screen

    func testEveryPurchaseHasAPlaceOnTheScreen() {
        let content = SuiteShowcaseContent.monkr()
        XCTAssertEqual(content.featured, Self.own, "Monkr's own plans are the three tiles")
        XCTAssertEqual(content.preselected, "\(Self.bundle).pro.yearly")
        XCTAssertEqual(content.bundles.map(\.tier), [.suite, .ultimate])
        XCTAssertEqual(Set(MonkrPlans.productIDs), Self.all)
        XCTAssertEqual(MonkrPlans.productIDs.count, Self.all.count, "nothing is listed twice")
    }

    func testEveryPictureShips() {
        for name in ["hero", "video-in-4k", "clear-backgrounds", "larger-pictures", "phones-in-3d"].flatMap({ ["Paywall-\($0)", "Paywall-\($0)-wide"] }) + ["SuiteIcon-\(Self.bundle)"] {
            #if canImport(UIKit)
            XCTAssertNotNil(UIImage(named: name), name)
            #else
            XCTAssertNotNil(NSImage(named: name), name)
            #endif
        }
    }

    func testTheSupportNoteIsTheSharedOneAndTheColorsKeepTheHouseRule() {
        XCTAssertEqual(SupportNote.text, SuiteCopy.supportNote)
        XCTAssertEqual(SuiteShowcaseContent.monkr().supportNote, SupportNote.text)
        XCTAssertEqual(SuiteShowcaseStyle.monkr.dark.forbiddenColors, [])
    }

    /// Each feature the screen names is one the app really holds back, and what it calls free is free.
    func testTheScreenOnlyPromisesWhatTheExportRulesHoldBack() {
        let phone = MonkrProject.CanvasSize(width: 1320, height: 2868)
        func video(_ change: (inout VideoExporter.Settings) -> Void) -> Set<ProFeature> {
            var s = VideoExporter.Settings()
            s.codec = .h264; s.fps = 30; s.scale = ExportPolicy.fitScale(for: phone); s.steps = [.init(preset: "float", start: 0, end: 1000)]
            change(&s)
            return ExportPolicy.required(for: s, canvas: phone)
        }
        XCTAssertEqual(video { _ in }, [], "1080p video is free")
        XCTAssertEqual(ExportPolicy.required(forStillScale: 1, canvas: phone), [], "stills are free")
        XCTAssertEqual(video { $0.scale = 1 }, [.video4K])
        XCTAssertEqual(video { $0.fps = 60 }, [.video60fps])
        XCTAssertEqual(video { $0.codec = .hevc }, [.hevcVideo])
        XCTAssertEqual(video { $0.codec = .hevcAlpha }, [.alphaVideo])
        XCTAssertEqual(ExportPolicy.required(forStillScale: 3, canvas: .init(width: 1000, height: 1000)), [.highResStills])
        XCTAssertEqual(ExportPolicy.freeMaxStillLongEdge, 4096)
        var project = MonkrDocument().project
        XCTAssertEqual(ExportPolicy.required(for: project), [], "a flat device is free")
        DeviceEditing.set3D(true, at: 0, in: &project)
        XCTAssertEqual(ExportPolicy.required(for: project), [.device3D])
    }

    // MARK: Nobody is sold what they have

    func testWhoIsOfferedWhat() {
        func offered(isPro: Bool, held: SuiteTier?) -> [SuiteTier?] {
            [nil, .suite, .ultimate].filter { !MonkrPlans.owns($0, isPro: isPro, held: held) }
        }
        XCTAssertEqual(offered(isPro: false, held: nil), [nil, .suite, .ultimate], "everything is for sale to someone new")
        XCTAssertEqual(offered(isPro: true, held: nil), [.suite, .ultimate], "a Monkr plan leaves the bundles")
        XCTAssertEqual(offered(isPro: true, held: .suite), [.ultimate], "the Suite leaves only Ultimate")
        XCTAssertEqual(offered(isPro: true, held: .ultimate), [], "Ultimate leaves nothing")
        XCTAssertEqual(offered(isPro: false, held: .playerWon), [nil, .suite, .ultimate], "Player Won doesn't cover Monkr")
    }

    // MARK: Buying, against the local test plans (invented prices)

    /// The session's calls block, so they run off the main thread; then wait until StoreKit serves the products.
    private func makeSession() async throws -> SKTestSession {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "MonkrTestPlans", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        await Task.detached {
            session.resetToDefaultState()
            session.clearTransactions()
            session.disableDialogs = true
        }.value
        for _ in 0..<40 {
            if let products = try? await Product.products(for: MonkrPlans.productIDs), products.count == Self.all.count { return session }
            try await Task.sleep(for: .milliseconds(500))
        }
        XCTFail("StoreKit never served the test plans")
        return session
    }

    /// Leaves the app as it was, for the tests that expect nothing paid. Set by hand, because Monkr keeps what it knew while Apple's
    /// record can't be read.
    private func forgetPurchases(_ session: SKTestSession) async throws {
        await Task.detached { session.clearTransactions() }.value
        for _ in 0..<40 {
            var left = false
            for await _ in StoreKit.Transaction.currentEntitlements { left = true }
            if !left { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        Entitlements.shared.apply(isPro: false)
        await MonkrSuite.shared.refresh()
        XCTAssertFalse(Entitlements.shared.isPro, "without a purchase nothing is unlocked")
    }

    func testTheStoreOffersEveryPurchaseAndAPlanUnlocksMonkr() async throws {
        let session = try await makeSession()
        try await forgetPurchases(session)
        let store = MonkrPlans.store()
        await store.load()
        XCTAssertEqual(Set(store.offers.map(\.id)), Self.all, "every purchase is in the store's offers")
        XCTAssertTrue(store.offers.allSatisfy { !$0.owned && !$0.displayPrice.isEmpty })

        let bought = await store.buy("\(Self.bundle).pro.yearly")
        XCTAssertEqual(bought, .bought)
        XCTAssertTrue(Entitlements.shared.isPro, "a Monkr plan unlocks every extra")
        XCTAssertEqual(Set(store.offers.filter(\.owned).map(\.id)), Set(Self.own), "the bundles stay for sale")
        try await forgetPurchases(session)
    }

    func testTheLifetimeUnlocksMonkr() async throws {
        let session = try await makeSession()
        let store = MonkrPlans.store()
        await store.load()
        let bought = await store.buy("\(Self.bundle).lifetime")
        XCTAssertEqual(bought, .bought)
        XCTAssertTrue(Entitlements.shared.isPro)
        try await forgetPurchases(session)
    }
}
