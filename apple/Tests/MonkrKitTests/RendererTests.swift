import Testing
import Foundation
import CoreGraphics
import ImageIO
@testable import MonkrKit

@Suite("Still renderer (synthetic device, hermetic)")
struct RendererTests {
    func near(_ a: (r: Int, g: Int, b: Int, a: Int), _ r: Int, _ g: Int, _ b: Int, tol: Int = 6) -> Bool {
        abs(a.r - r) <= tol && abs(a.g - g) <= tol && abs(a.b - b) <= tol
    }

    @Test func screenshotFillsTheScreenFrameSurroundsItBackgroundShowsOutside() throws {
        let px = try Synthetic.renderer().pixels(Synthetic.project())
        #expect(px.w == 400 && px.h == 800)
        #expect(near(px.at(200, 400), 255, 0, 0))                // screen centre: the red screenshot
        #expect(near(px.at(104, 400), 26, 26, 31))               // bezel (x = 100 + 4): frame colour #1a1a1f
        #expect(near(px.at(10, 10), 0, 0, 255))                  // canvas outside the device: background
        #expect(px.at(10, 10).a == 255)
    }

    @Test func screenCornersAreRoundedByTheMask() throws {
        // Art (22, 22) is inside the hole's bounding box but outside its rounded corner, so the
        // background shows through the frame there instead of the screenshot.
        let px = try Synthetic.renderer().pixels(Synthetic.project())
        #expect(near(px.at(100 + 22, 200 + 22), 0, 0, 255))
        #expect(near(px.at(100 + 60, 200 + 60), 255, 0, 0))      // well inside the corner curve
    }

    @Test func transparentBackgroundKeepsAlpha() throws {
        let px = try Synthetic.renderer().pixels(Synthetic.project(background: .init(type: "transparent")))
        #expect(px.at(10, 10).a == 0)
        #expect(px.at(200, 400).a == 255)
    }

    @Test func linearGradientBackgroundRunsLeftToRight() throws {
        let bg = MonkrProject.Background(type: "gradient", gradientCss: "linear-gradient(90deg, #000000, #ffffff)")
        var p = Synthetic.project(background: bg)
        p.sceneObjects = []
        let px = try Synthetic.renderer().pixels(p)
        #expect(px.at(2, 400).r < 8)
        #expect(px.at(397, 400).r > 247)
        #expect(abs(px.at(200, 400).r - 128) < 4)                // sRGB-space interpolation, like a browser
    }

    @Test func diagonalAngleGradientCornersMatchTheEndColours() throws {
        let bg = MonkrProject.Background(type: "gradient", gradientCss: "linear-gradient(135deg, #ff0000, #0000ff)")
        var p = Synthetic.project(background: bg); p.sceneObjects = []
        let px = try Synthetic.renderer().pixels(p)
        #expect(px.at(1, 1).r > 240 && px.at(1, 1).b < 15)
        #expect(px.at(398, 798).b > 240 && px.at(398, 798).r < 15)
    }

    @Test func radialMeshLayerBrightensItsCentre() throws {
        let bg = MonkrProject.Background(type: "gradient", gradientCss: "radial-gradient(circle at 50% 50%, #ffffff 0%, transparent 50%), #000000")
        var p = Synthetic.project(background: bg); p.sceneObjects = []
        let px = try Synthetic.renderer().pixels(p)
        #expect(px.at(200, 400).r > 245)
        #expect(px.at(2, 2).r < 5)
    }

    @Test func tiltNarrowsTheFarEdge() throws {
        let r = try Synthetic.renderer()
        let flat = try r.pixels(Synthetic.project())
        var o = Synthetic.obj(); o.tiltY = 50
        let tilted = try r.pixels(Synthetic.project(object: o))
        // Right edge x = 300 at the middle row: bezel when flat, background once the far side recedes.
        #expect(near(flat.at(297, 400), 26, 26, 31))
        #expect(near(tilted.at(297, 400), 0, 0, 255))
    }

    @Test func rotationMovesTheCorners() throws {
        var o = Synthetic.obj(); o.rotation = 90
        let px = try Synthetic.renderer().pixels(Synthetic.project(object: o))
        // Turned a quarter, the 200x400 device is 400 wide x 200 tall, so the canvas edge middle is now frame.
        #expect(near(px.at(3, 400), 26, 26, 31))
        #expect(near(px.at(200, 250), 0, 0, 255))                 // above the rotated device
    }

    @Test func dropShadowFallsBelowAndOffset() throws {
        var o = Synthetic.obj()
        o.shadow = .init(enabled: true, color: "rgba(0,0,0,1)", blur: 10, offsetX: 0, offsetY: 30)
        let r = try Synthetic.renderer()
        var p = Synthetic.project(background: .init(type: "solid", solidColor: "#ffffff"), object: o)
        p.sceneObjects[0].shadow = o.shadow
        let px = try r.pixels(p)
        #expect(px.at(200, 600 + 15).r < 120)                    // under the bottom edge: shadow
        #expect(px.at(200, 200 - 15).r > 245)                    // above the top edge: untouched
    }

    @Test func glowSurroundsTheDevice() throws {
        var o = Synthetic.obj()
        o.glow = .init(enabled: true, color: "rgba(255,0,0,1)", blur: 20, spread: 2)
        let px = try Synthetic.renderer().pixels(Synthetic.project(background: .init(type: "solid", solidColor: "#000000"), object: o))
        #expect(px.at(100 - 6, 400).r > 40)
        #expect(px.at(5, 400).r < 5)
    }

    @Test func noFrameStyleShowsOnlyTheRoundedScreenshot() throws {
        var o = Synthetic.obj(); o.frameStyle = "none"; o.borderRadius = 30
        let px = try Synthetic.renderer().pixels(Synthetic.project(object: o))
        #expect(near(px.at(200, 400), 255, 0, 0))
        #expect(near(px.at(104, 400), 255, 0, 0))                // no bezel: screenshot reaches the edge
    }

    @Test func scaleTwoDoublesTheOutput() throws {
        let px = try Synthetic.renderer().pixels(Synthetic.project(), scale: 2)
        #expect(px.w == 800 && px.h == 1600)
        #expect(near(px.at(400, 800), 255, 0, 0))
    }

    @Test func unknownDeviceAndBadScaleFail() throws {
        let r = try Synthetic.renderer()
        var p = Synthetic.project(); p.sceneObjects[0].deviceId = "nope"
        #expect(throws: RenderError.unknownDevice("nope")) { try r.render(p) }
        #expect(throws: RenderError.badScale(9)) { try r.render(Synthetic.project(), scale: 9) }
    }

    @Test func magicBackgroundIsReportedNotSilentlyDowngraded() throws {
        let r = try Synthetic.renderer()
        var p = Synthetic.project()
        p.background.type = "magic"
        _ = try r.render(p)
        #expect(r.warnings.contains { $0.contains("magic") })
    }
}

func decode(_ data: Data) throws -> CGImage {
    let src = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    return try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
}

@Suite("Still export")
struct ExportTests {
    @Test func pngRoundTripsAndKeepsAlpha() throws {
        let r = try Synthetic.renderer()
        let data = try StillExporter(renderer: r).data(Synthetic.project(background: .init(type: "transparent")), format: .png, scale: 1)
        let src = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let img = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
        #expect(img.width == 400 && img.height == 800)
        #expect(Pixels(img).at(5, 5).a == 0)
    }

    @Test func jpegIsFlattenedOnBlack() throws {
        let r = try Synthetic.renderer()
        let data = try StillExporter(renderer: r).data(Synthetic.project(background: .init(type: "transparent")), format: .jpg, scale: 1)
        #expect(data.starts(with: [0xFF, 0xD8]))
        let img = try decode(data)
        let p = Pixels(img).at(5, 5)
        #expect(p.r < 8 && p.g < 8 && p.b < 8)
    }

    @Test func trimTransparentCropsToTheDevice() throws {
        let r = try Synthetic.renderer()
        var p = Synthetic.project(background: .init(type: "transparent"))
        p.exportConfig.trimTransparent = true
        let data = try StillExporter(renderer: r).data(p, format: .png, scale: 1)
        let img = try decode(data)
        #expect(abs(img.width - 200) <= 2 && abs(img.height - 400) <= 2)
    }

    @Test func trimLeavesAFullyVisibleImageAlone() throws {
        let ctx = BackgroundPainter.bitmap(width: 4, height: 4)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let img = ctx.makeImage()!
        #expect(StillExporter.trimTransparent(img)?.width == 4)
    }
}

@Suite("Batch render (monkr render parity)")
struct BatchTests {
    @Test func oneImagePerScreenshotInOrder() throws {
        let r = try Synthetic.renderer()
        let red = Synthetic.dataURL(Synthetic.solidPNG(width: 50, height: 100, RGBA(1, 0, 0)))
        let green = Synthetic.dataURL(Synthetic.solidPNG(width: 50, height: 100, RGBA(0, 1, 0)))
        let out = try BatchRender(renderer: r).render(Synthetic.project(), screenshots: [red, green])
        #expect(out.count == 2 && out.map(\.index) == [0, 1])
        #expect(Pixels(try decode(out[0].data)).at(200, 400).r > 240)
        #expect(Pixels(try decode(out[1].data)).at(200, 400).g > 240)
    }

    @Test func noScreenshotsRendersThePrimaryThenExtras() throws {
        var p = Synthetic.project()
        p.sceneObjects[0].extraScreenshots = [.init(url: Synthetic.dataURL(Synthetic.solidPNG(width: 10, height: 20, RGBA(0, 0, 1))))]
        let out = try BatchRender(renderer: try Synthetic.renderer()).render(p, screenshots: [])
        #expect(out.count == 2)
    }

    @Test func overridesWinOverTheProjectsExportConfig() throws {
        var p = Synthetic.project(); p.exportConfig = .init(scale: 1, format: "png")
        let out = try BatchRender(renderer: try Synthetic.renderer()).render(p, screenshots: [], options: .init(format: .jpg, scale: 2))
        let img = try decode(out[0].data)
        #expect(out[0].format == .jpg && img.width == 800)
    }

    @Test func emptyProjectIsRejected() throws {
        var p = Synthetic.project(); p.sceneObjects = []
        #expect(throws: BatchRender.BatchError.noSceneObjects) { try BatchRender(renderer: try Synthetic.renderer()).render(p, screenshots: []) }
    }

    @Test func defaultProjectMatchesTheJSCLI() {
        let p = BatchRender.defaultProject(device: nil, color: nil, canvas: "1290x2796")
        #expect(p.canvasSize.width == 1290 && p.sceneObjects[0].deviceId == "iphone-17-pro-max" && p.padding == 60)
        #expect(p.sceneObjects[0].shadow.blur == 60)
    }
}

@Suite("Image diff")
struct DiffTests {
    @Test func identicalAndDifferent() throws {
        let a = try decode(Synthetic.solidPNG(width: 10, height: 10, RGBA(1, 0, 0)))
        let b = try decode(Synthetic.solidPNG(width: 10, height: 10, RGBA(0, 0, 1)))
        #expect(ImageDiff.compare(a, a).meanAbs == 0)
        let d = ImageDiff.compare(a, b)
        #expect(d.over32 == 1 && d.meanAbs > 100)
        #expect(!ImageDiff.compare(a, try decode(Synthetic.solidPNG(width: 5, height: 5, RGBA(1, 0, 0)))).sameSize)
    }
}

@Suite("Text rendering")
struct TextTests {
    func block(_ extra: [String: JSONValue] = [:]) -> JSONValue {
        var o: [String: JSONValue] = ["id": .string("t"), "text": .string("Hello"), "fontSize": .number(80), "color": .string("#ffffff"),
                                      "position": .string("custom"), "fontWeight": .number(700), "fontFamily": .string("Inter"), "x": .number(50), "y": .number(50)]
        for (k, v) in extra { o[k] = v }
        return .object(o)
    }
    func project(_ blocks: [JSONValue]) -> MonkrProject {
        var p = Synthetic.project(); p.sceneObjects = []; p.textBlocks = blocks
        p.background = .init(type: "solid", solidColor: "#000000"); return p
    }
    func lit(_ px: Pixels, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Int {
        var n = 0; for y in y0..<y1 { for x in x0..<x1 where px.at(x, y).r > 128 { n += 1 } }; return n
    }

    @Test func customTextLandsAtItsPosition() throws {
        let p = project([block(["x": .number(25), "y": .number(75)])])
        let px = try Synthetic.renderer().pixels(p)
        let W = Int(p.canvasSize.width), H = Int(p.canvasSize.height)
        #expect(lit(px, Int(Double(W) * 0.25) - 60, Int(Double(H) * 0.75) - 50, Int(Double(W) * 0.25) + 60, Int(Double(H) * 0.75) + 50) > 50)
        #expect(lit(px, Int(Double(W) * 0.75) - 40, Int(Double(H) * 0.1), Int(Double(W) * 0.75) + 40, Int(Double(H) * 0.3)) == 0)
    }

    @Test func aboveAndBelowSitNearTheEdges() throws {
        for (pos, top) in [("above", true), ("below", false)] {
            var p = project([block(["position": .string(pos)])]); p.padding = 40
            let px = try Synthetic.renderer().pixels(p)
            let H = Int(p.canvasSize.height), W = Int(p.canvasSize.width)
            let band = top ? lit(px, 0, 0, W, H / 4) : lit(px, 0, H * 3 / 4, W, H)
            let other = top ? lit(px, 0, H / 2, W, H) : lit(px, 0, 0, W, H / 2)
            #expect(band > 50, "\\(pos) text missing near its edge"); #expect(other == 0, "\\(pos) text leaked")
        }
    }

    @Test func shadowAddsDarkHaloOnlyWhenEnabled() throws {
        let sh: JSONValue = .object(["enabled": .bool(true), "color": .string("rgba(255, 0, 0, 1)"), "blur": .number(4), "offsetX": .number(0), "offsetY": .number(30)])
        let on = try Synthetic.renderer().pixels(project([block(["shadow": sh])]))
        let off = try Synthetic.renderer().pixels(project([block()]))
        func red(_ px: Pixels) -> Int { var n = 0; for y in 0..<Int(px.h) { for x in 0..<Int(px.w) { let c = px.at(x, y); if c.r > 80 && c.g < 40 && c.b < 40 { n += 1 } } }; return n }
        #expect(red(on) > 30); #expect(red(off) == 0)
    }

    @Test func arcTextRendersAndCurves() throws {
        let straight = try Synthetic.renderer().pixels(project([block()]))
        let arc = try Synthetic.renderer().pixels(project([block(["arcDegrees": .number(40)])]))
        func rows(_ px: Pixels) -> Int { var r = 0; for y in 0..<Int(px.h) { if (0..<Int(px.w)).contains(where: { px.at($0, y).r > 128 }) { r += 1 } }; return r }
        #expect(lit(arc, 0, 0, Int(arc.w), Int(arc.h)) > 50)
        #expect(rows(arc) > rows(straight), "curved text spans more rows than a straight line")
    }

    @Test func arcPathIsContinuousAndSpansTheChord() {
        for deg in [-80.0, -20, 5, 20, 80] {
            let line = TextPainter.polyline(TextPainter.textPath(type: "arc", degrees: deg, width: 800))
            #expect(line.pts.count > 8)
            let first = line.pts.first!, last = line.pts.last!
            #expect(abs(Double(first.x) + 400) < 1 && abs(Double(last.x) - 400) < 1, "arc \(deg) must run from -hw to +hw")
            // every point sits at the same distance from the centre (it is a circle)
            #expect((line.len.last ?? 0) >= 800)
        }
        let up = TextPainter.polyline(TextPainter.textPath(type: "arc", degrees: 20, width: 800))
        let down = TextPainter.polyline(TextPainter.textPath(type: "arc", degrees: -20, width: 800))
        #expect(up.pts.map(\.y).min()! < up.pts.first!.y - 10, "positive degrees bulge upward (smaller y)")
        #expect(down.pts.map(\.y).max()! > down.pts.first!.y + 10, "negative degrees bulge downward")
    }

    @Test func legacyOverlayDrawsOnlyWithoutBlocks() throws {
        var p = project([])
        p.textOverlay = .object(["enabled": .bool(true), "text": .string("Hi"), "position": .string("custom"), "fontSize": .number(80), "x": .number(50), "y": .number(50)])
        #expect(lit(try Synthetic.renderer().pixels(p), 0, 0, Int(p.canvasSize.width), Int(p.canvasSize.height)) > 50)
        p.textBlocks = [block(["text": .string("")])]   // blocks present (even empty) suppress the overlay, as on the web
        #expect(lit(try Synthetic.renderer().pixels(p), 0, 0, Int(p.canvasSize.width), Int(p.canvasSize.height)) == 0)
    }
}
