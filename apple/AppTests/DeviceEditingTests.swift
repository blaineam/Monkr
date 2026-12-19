import XCTest
@testable import Monkr
import MonkrKit

@MainActor
final class DeviceEditingTests: XCTestCase {
    private func project() -> MonkrProject { MonkrDocument().project }

    func testAddingThenRemovingTheOnlyDeviceLeavesAnEmptyMockup() {
        var p = project()
        let first = p.sceneObjects[0].id
        XCTAssertNil(DeviceEditing.remove(id: first, from: &p))
        XCTAssertTrue(p.sceneObjects.isEmpty)
        let id = DeviceEditing.add(to: &p)
        XCTAssertEqual(p.sceneObjects.count, 1)
        XCTAssertEqual(p.sceneObjects[0].id, id)
        XCTAssertNil(p.sceneObjects[0].screenshotUrl)
        XCTAssertEqual(DeviceEditing.index(of: "stale", in: p), 0)
    }

    func testRemoveSelectsTheNeighbourAndAnyDeviceCanGo() {
        var p = project()
        let a = p.sceneObjects[0].id
        let b = DeviceEditing.add(to: &p), c = DeviceEditing.add(to: &p)
        XCTAssertEqual(DeviceEditing.remove(id: b, from: &p), c)
        XCTAssertEqual(DeviceEditing.remove(id: c, from: &p), a)
        XCTAssertEqual(p.sceneObjects.map(\.id), [a])
    }

    func testChangeKeepsTheScreenshotAndPicksTheNewModelsFirstColour() throws {
        var p = project()
        p.sceneObjects[0].screenshotUrl = "data:image/png;base64,AA=="
        p.sceneObjects[0].x = 33
        let id = p.sceneObjects[0].id
        let target = try XCTUnwrap(DeviceRegistry.bundled.devices.first { $0.id != p.sceneObjects[0].deviceId && $0.colors.count > 0 })
        DeviceEditing.change(id: id, to: target, in: &p)
        XCTAssertEqual(p.sceneObjects[0].deviceId, target.id)
        XCTAssertEqual(p.sceneObjects[0].deviceColorId, target.colors.first?.id)
        XCTAssertEqual(p.sceneObjects[0].screenshotUrl, "data:image/png;base64,AA==")
        XCTAssertEqual(p.sceneObjects[0].x, 33)
    }

    func testAnEmptyMockupStillRenders() throws {
        var p = project()
        p.sceneObjects = []
        guard let art = BundleArtSource() else { return XCTFail("art missing") }
        let r = MonkrRenderer(registry: .bundled, art: art)
        XCTAssertNoThrow(try r.previewImage(p, longEdge: 200))
    }

    func testWebProjectFixtureOpens() throws {
        let json = #"{"version":3,"sceneObjects":[{"id":"a","deviceId":"ipad-air","x":20},{"id":"b","deviceId":"iphone-17-pro-max"}],"canvasSize":{"width":1200,"height":800}}"#
        let p = try MonkrProject(data: Data(json.utf8))
        XCTAssertEqual(p.sceneObjects.count, 2)
    }
}
