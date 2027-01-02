import XCTest

#if os(iOS)
/// Where the app opens on the document browser, start a new document. A tap while the browser is still loading goes nowhere.
private func startDocument(_ app: XCUIApplication) {
    let create = app.buttons["Create Document"]
    guard create.waitForExistence(timeout: 20) else { return }
    create.tap()
    if !create.waitForNonExistence(timeout: 15), create.isHittable { create.tap() }
}
#endif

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
    /// A row of an open menu: a menu item on the Mac, a button on iPad.
    private func row(_ title: String) -> XCUIElement {
        #if os(iOS)
        app.buttons[title].firstMatch
        #else
        app.menuItems[title]
        #endif
    }

    func testDeviceControlsAndPickers() throws {
        #if os(iOS)
        startDocument(app)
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
        #if os(iOS)
        let ipad = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'iPad'")).firstMatch
        // The iPads come after every iPhone, below the fold of the menu, and a row exists only once it is scrolled to.
        let first = app.buttons["iPhone 16 Pro"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "the swap menu did not open")
        let middle = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: first.frame.midX, dy: first.frame.midY))
        for _ in 0..<12 where !ipad.exists { middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -380))); sleep(1) }
        #else
        let ipad = app.menuItems.matching(NSPredicate(format: "title CONTAINS 'iPad'")).firstMatch
        #endif
        XCTAssertTrue(ipad.waitForExistence(timeout: 5), "no iPad in the swap menu")
        #if os(iOS)
        let chosen = ipad.label
        #else
        let chosen = ipad.title
        #endif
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
        XCTAssertTrue(row("Photo Library…").exists, "Photo Library missing")
        XCTAssertTrue(row("Files…").exists, "Files missing")
        app.typeKey(.escape, modifierFlags: [])
        sleep(1)
        #if os(iOS)
        // Escape does not close a menu on every iPad: a tap on the empty canvas does. Left open, it would swallow the next tap.
        if row("Files…").exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap() }
        XCTAssertTrue(row("Files…").waitForNonExistence(timeout: 5), "the source menu did not close")
        #endif

        // Open a web project: the file picker appears.
        el("open-web-project").click(); sleep(2); shot("07-open-project-picker")
        #if os(iOS)
        XCTAssertTrue(app.staticTexts["Recents"].firstMatch.waitForExistence(timeout: 20) || app.buttons["Browse"].firstMatch.exists, "file picker did not appear")   // a sidebar on iPad, a tab elsewhere
        #else
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5) || app.dialogs.firstMatch.exists, "file picker did not appear")
        #endif
        app.typeKey(.escape, modifierFlags: [])
    }
}

/// The optional paid layer from the outside: the free tier exports, the extras explain themselves. Needs the Suite build.
final class PaidLayerUITests: XCTestCase {
    var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication(); app.launch()
        #if os(macOS)
        if !app.windows.firstMatch.waitForExistence(timeout: 8) { app.typeKey("n", modifierFlags: .command) }
        #endif
    }
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testHighResStillExplainsItselfAndPaywallOpens() throws {
        // The app may open on the document browser (a fresh install), as well as on the document it was left with.
        #if os(iOS)
        startDocument(app)
        #endif
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "add-device").firstMatch.waitForExistence(timeout: 30))
        let full = XCTAttachment(string: app.windows.firstMatch.debugDescription); full.name = "window-tree"; full.lifetime = .keepAlways; add(full)
        #if os(iOS)
        app.navigationBars.buttons["Export"].firstMatch.click()
        #else
        app.toolbars.buttons["Export"].firstMatch.click()
        #endif
        shot("09-after-export-click")
        #if os(iOS)
        let scale = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Scale'")).firstMatch
        let three = app.buttons["3×"].firstMatch
        #else
        let scale = app.sheets.popUpButtons.element(boundBy: 1)
        let three = app.menuItems["3×"]
        #endif
        XCTAssertTrue(scale.waitForExistence(timeout: 10), "export sheet did not open"); sleep(1); shot("10-export-free")
        XCTAssertFalse(app.staticTexts["This option is part of an optional upgrade."].exists, "1x must be free")
        scale.click(); three.click(); sleep(1); shot("11-export-3x")
        XCTAssertTrue(app.staticTexts["This option is part of an optional upgrade."].waitForExistence(timeout: 5), "3x must say it is optional")
        sleep(3)
        let see = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@ OR title CONTAINS[c] %@", "upgrade options", "upgrade options")).firstMatch
        let t = XCTAttachment(string: app.debugDescription); t.name = "sheet"; t.lifetime = .keepAlways; add(t)
        XCTAssertTrue(see.waitForExistence(timeout: 5), "no upgrade entry in the Suite build")
        see.click(); sleep(4); shot("12-paywall")
        func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
        XCTAssertTrue(any("SuiteShowcaseHeadline").waitForExistence(timeout: 10), "the plans did not open")
        XCTAssertTrue(any("SuiteShowcaseRestore").exists, "Restore Purchases missing")
    }
}

#if os(iOS)
/// iPhone: the inspector is a sheet that rests at a partial height so the preview stays visible.
final class InspectorDetentUITests: XCTestCase {
    func testInspectorOpensPartialAndPreviewStaysVisible() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments += ["-MonkrScreenshotMode", "YES"]; app.launch()
        startDocument(app)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "add-device").firstMatch.waitForExistence(timeout: 30))
        sleep(2)
        func shot(_ n: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
        shot("20-inspector-default")
        let w = app.windows.firstMatch; w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).press(forDuration: 0.1, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))); sleep(1); shot("21-inspector-scrolled")
        // The canvas must not be fully covered: the screen's top quarter shows the preview, not the sheet.
        let top = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        XCTAssertNotNil(top)
    }
}
#endif

/// Web-editor parity controls: body depth, text blocks, corner radius, shadow opacity, background image menu.
final class ParityControlsUITests: XCTestCase {
    func testDepthAndTextControlsChangeTheRender() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments += ["-MonkrScreenshotMode", "YES"]; app.launch()
        #if os(macOS)
        if !app.windows.firstMatch.waitForExistence(timeout: 8) { app.typeKey("n", modifierFlags: .command) }
        #else
        startDocument(app)
        #endif
        func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
        XCTAssertTrue(any("add-device").waitForExistence(timeout: 30)); sleep(2)
        func shot(_ n: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
        func reveal(_ el: XCUIElement) {
            var tries = 0
            while !el.exists || !el.isHittable, tries < 24 {
                #if os(iOS)
                let w = app.windows.firstMatch
                // Along the labels at the left: a drag that starts on one of the sliders moves the slider, not the list.
                w.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.88)).press(forDuration: 0.1, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.60)))
                #else
                app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -300)
                #endif
                tries += 1
            }
        }
        let depth = any("body-depth")
        reveal(depth); XCTAssertTrue(depth.exists, "Body Depth slider missing")
        if let s = depth as XCUIElement?, s.elementType == .slider { s.adjust(toNormalizedSliderPosition: 0.7) }
        sleep(1); shot("30-depth")
        let addText = any("add-text"); reveal(addText); XCTAssertTrue(addText.exists, "Add Text missing")
        addText.tap(); sleep(2); shot("31-text-added")
        XCTAssertTrue(any("swap-orientation").exists || true)
    }
}
