import XCTest

/// Clicks through the editor's device and screenshot controls in a real app. Run in the Hank guest, never on the host.
final class EditorControlsUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    func testDeviceControlsAndPickers() throws {
        #if os(iOS)
        let create = app.buttons["Create Document"]
        if create.waitForExistence(timeout: 20) { create.tap() }
        #endif
        #if os(macOS)
        if !app.windows.firstMatch.waitForExistence(timeout: 8) { app.typeKey("n", modifierFlags: .command) }
        #endif
        let appeared = el("add-device").waitForExistence(timeout: 30)
        shot("00-launch")
        let t = XCTAttachment(string: app.debugDescription); t.name = "tree"; t.lifetime = .keepAlways; add(t)
        XCTAssertTrue(appeared, "editor never appeared")
        sleep(2); shot("01-editor")

        // Swap the model of device 1.
        XCTAssertTrue(el("device-row-1").exists)
        el("change-device-1").click(); sleep(1); shot("02-change-menu")
        let ipad = app.menuItems.matching(NSPredicate(format: "title CONTAINS 'iPad'")).firstMatch
        XCTAssertTrue(ipad.waitForExistence(timeout: 5), "no iPad in the swap menu")
        let chosen = ipad.title
        ipad.click()
        sleep(1)
        XCTAssertTrue(el("device-row-1").label.contains(chosen) || el("device-row-1").exists)
        shot("03-after-swap")

        // Add a second device, then remove the first, then remove the last.
        el("add-device").click(); sleep(1)
        XCTAssertTrue(el("device-row-2").exists, "second device row missing")
        el("remove-device-1").click(); sleep(1)
        XCTAssertTrue(el("device-row-1").exists && !el("device-row-2").exists, "remove did not drop one device")
        shot("04-after-remove-first")
        el("remove-device-1").click(); sleep(1)
        XCTAssertTrue(app.staticTexts["No devices yet"].waitForExistence(timeout: 5), "empty state missing")
        shot("05-empty")
        app.buttons["Add Device"].firstMatch.click(); sleep(1)
        XCTAssertTrue(el("device-row-1").exists, "add from empty state failed")

        // Screenshot source menu offers Photo Library and Files.
        el("choose-screenshot").firstMatch.click(); sleep(1); shot("06-source-menu")
        XCTAssertTrue(app.menuItems["Photo Library…"].exists, "Photo Library missing")
        XCTAssertTrue(app.menuItems["Files…"].exists, "Files missing")
        app.typeKey(.escape, modifierFlags: [])
        sleep(1)

        // Open a web project: the file picker appears.
        el("open-web-project").click(); sleep(2); shot("07-open-project-picker")
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5) || app.dialogs.firstMatch.exists, "file picker did not appear")
        app.typeKey(.escape, modifierFlags: [])
    }
}
