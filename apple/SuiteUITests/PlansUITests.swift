#if os(iOS)
import StoreKitTest
import XCTest

/// The plans as a buyer meets them, and one App Review picture for each purchase. Needs the Suite build in a simulator. The test starts its
/// own StoreKit session: `.suite-inputs/MonkrReviewPlans.storekit` (the App Store's prices, made by tools/make-review-prices.py and never
/// committed) when it is there, otherwise the test plans with invented prices. Pictures with invented prices say so in their name.
@MainActor
final class PlansUITests: XCTestCase {
    private var session: SKTestSession?     // kept alive for the whole test
    private static let bundle = "com.blainemiller.Monkr"
    private static let purchases = ["pro.monthly", "pro.yearly", "lifetime", "suite.suite.monthly", "suite.suite.yearly",
                                    "suite.ultimate.monthly", "suite.ultimate.yearly", "suite.ultimate.lifetime"].map { "\(bundle).\($0)" }

    override func setUp() async throws { continueAfterFailure = false }

    /// Returns whether the prices are the App Store's.
    @discardableResult private func startStore(review: Bool) throws -> Bool {
        let real = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".suite-inputs/MonkrReviewPlans.storekit")
        let useReal = review && FileManager.default.isReadableFile(atPath: real.path)
        let test = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "MonkrTestPlans", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: useReal ? real : test)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        self.session = session
        return useReal
    }

    private func open(_ id: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-MonkrPlan", id, "-MonkrScreenshotMode", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let create = app.buttons["Create Document"]
        if create.waitForExistence(timeout: 20) {
            create.tap()
            // A tap while the document browser is still loading goes nowhere.
            if !create.waitForNonExistence(timeout: 15), create.isHittable { create.tap() }
        }
        return app
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    func testReviewPictureOfEveryPurchase() throws {
        let real = try startStore(review: true)
        for id in Self.purchases {
            let app = open(id)
            let tile = el(app, "SuiteOffer.\(id)")
            XCTAssertTrue(tile.waitForExistence(timeout: 30), "\(id) must be on the screen")
            XCTAssertTrue(tile.isSelected, "\(id) must be the selected purchase")
            sleep(3) // the sheet and its pictures settle
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            a.name = (real ? "review-" : "invented-prices-") + id; a.lifetime = .keepAlways; add(a)
            app.terminate()
        }
    }

    func testAPurchaseClosesTheScreenAndIsNotSoldAgain() throws {
        try startStore(review: false)
        let yearly = "\(Self.bundle).pro.yearly"
        var app = open(yearly)
        XCTAssertTrue(el(app, "SuiteOffer.\(yearly)").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "SuiteShowcaseRestore").exists)
        XCTAssertTrue(el(app, "SuiteRenewalLine").exists)
        el(app, "SuiteShowcaseBuy").tap()
        XCTAssertTrue(el(app, "SuiteShowcaseHeadline").waitForNonExistence(timeout: 20), "the screen closes after a purchase")
        app.terminate()

        app = open("\(Self.bundle).suite.ultimate.yearly")
        XCTAssertTrue(el(app, "SuiteOffer.\(Self.bundle).suite.ultimate.yearly").waitForExistence(timeout: 30), "Ultimate is still for sale")
        XCTAssertFalse(el(app, "SuiteOffer.\(yearly)").exists)
        XCTAssertFalse(el(app, "SuiteOffer.\(Self.bundle).lifetime").exists)
    }
}
#endif
