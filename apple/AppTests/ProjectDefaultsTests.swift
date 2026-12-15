import XCTest
@testable import Monkr
import MonkrKit

@MainActor
final class ProjectDefaultsTests: XCTestCase {
    func testNewDocumentIsAWebCompatibleProject() throws {
        let doc = MonkrDocument()
        let data = try doc.project.encoded()
        let back = try MonkrProject(data: data)
        XCTAssertEqual(back.version, 3)
        XCTAssertEqual(back.sceneObjects.count, 1)
    }

    func testNothingPaidIsUnlockedByDefault() {
        XCTAssertTrue(Entitlements.shared.unlocked.isEmpty)
        XCTAssertEqual(Entitlements.shared.missing([.video4K]), [.video4K])
    }

    func testScreenshotDataURLSniffsJPEG() {
        XCTAssertTrue(ScreenshotLoader.dataURL(from: Data([0xFF, 0xD8, 0xFF])).hasPrefix("data:image/jpeg"))
        XCTAssertTrue(ScreenshotLoader.dataURL(from: Data([0x89, 0x50])).hasPrefix("data:image/png"))
    }
}

@MainActor
final class EntitlementsTests: XCTestCase {
    func testApplyingProUnlocksEveryOptionalExtraAndRevokes() {
        let e = Entitlements()
        e.apply(isPro: true)
        XCTAssertTrue(e.isPro)
        XCTAssertTrue(e.missing(Set(ProFeature.allCases)).isEmpty)
        e.apply(isPro: false)
        XCTAssertFalse(e.isPro)
        XCTAssertEqual(e.missing([.hevcVideo]), [.hevcVideo])
    }

    func testNoUpgradeButtonWithoutTheSuiteLayer() {
        XCTAssertFalse(Entitlements().canOfferUpgrade)
    }
}

@MainActor
final class AppExportTests: XCTestCase {
    func testTheAppsRendererWritesAPNGAndAShortFreeClip() async throws {
        let model = EditorModel()
        XCTAssertFalse(model.artMissing, "device art must ship inside the app bundle")
        var project = MonkrDocument().project
        project.canvasSize = .init(width: 400, height: 800)

        let png = try StillExporter(renderer: model.renderer).data(project, format: .png, scale: 1)
        XCTAssertGreaterThan(png.count, 1000)

        var s = VideoExporter.Settings()
        s.fps = 24; s.durationMs = 500; s.scale = ExportPolicy.fitScale(for: project.canvasSize)
        s.steps = [.init(preset: "float", start: 0, end: 500)]
        XCTAssertTrue(ExportPolicy.required(for: s, canvas: project.canvasSize).isEmpty, "a default clip must be free")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("monkr-app-test-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        _ = try await VideoExporter(renderer: model.renderer).export(project, settings: s, to: url) { _ in }
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        XCTAssertGreaterThan(size, 1000)
    }
}

final class ProductIDTests: XCTestCase {
    func testOwnProductIdsFollowTheBundleAndCarryNoPrices() {
        XCTAssertEqual(MonkrProducts.bundleID, "com.blainemiller.Monkr")
        XCTAssertEqual(Set(MonkrProducts.ownIDs), ["com.blainemiller.Monkr.lifetime", "com.blainemiller.Monkr.pro.monthly", "com.blainemiller.Monkr.pro.yearly"])
        for id in MonkrProducts.ownIDs {
            XCTAssertTrue(id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" }, "ASC ids allow letters, digits, dots and underscores: \(id)")
            XCTAssertNil(id.range(of: #"\d+\.\d{2}"#, options: .regularExpression), "no price in an id")
        }
    }
}
