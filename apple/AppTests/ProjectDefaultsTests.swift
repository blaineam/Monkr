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
