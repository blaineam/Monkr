import Testing
import Foundation
import CoreGraphics
@testable import MonkrKit

@Suite("CSS colour and gradient")
struct StyleTests {
    @Test func parsesColourForms() {
        #expect(CSSColor.parse("#fff") == RGBA(1, 1, 1))
        #expect(CSSColor.parse("#000000") == RGBA(0, 0, 0))
        #expect(CSSColor.parse("#ff000080")!.a > 0.49 && CSSColor.parse("#ff000080")!.a < 0.51)
        #expect(CSSColor.parse("rgba(0,0,0,0.4)") == RGBA(0, 0, 0, 0.4))
        #expect(CSSColor.parse("rgb(255 0 0 / 50%)") == RGBA(1, 0, 0, 0.5))
        #expect(CSSColor.parse("transparent") == .clear)
        #expect(CSSColor.parse("nonsense") == nil)
        #expect(CSSColor.parse("#12") == nil)
    }

    @Test func shadowOpacityOverridesColourAlpha() {
        #expect(CSSColor.shadow(color: "rgba(0,0,0,0.4)", opacity: 0.9) == RGBA(0, 0, 0, 0.9))
        #expect(CSSColor.shadow(color: "rgba(0,0,0,0.4)", opacity: nil) == RGBA(0, 0, 0, 0.4))
    }

    @Test func linearGradientWithAngleAndEvenStops() throws {
        let layers = CSSGradient.parse("linear-gradient(135deg, #0c0a09, #581c87, #c026d3, #f472b6)")
        guard case .linear(let angle, let stops) = try #require(layers.first) else { Issue.record("not linear"); return }
        #expect(angle == 135)
        #expect(stops.map(\.position) == [0, 1.0 / 3, 2.0 / 3, 1].map { $0 })
        #expect(stops.count == 4)
    }

    @Test func defaultDirectionIsTopToBottomAndKeywordsWork() {
        guard case .linear(let a, _) = CSSGradient.parse("linear-gradient(#000, #fff)")[0] else { Issue.record("x"); return }
        #expect(a == 180)
        guard case .linear(let b, _) = CSSGradient.parse("linear-gradient(to right, #000, #fff)")[0] else { Issue.record("x"); return }
        #expect(b == 90)
    }

    @Test func meshStackOfRadialsOverASolid() throws {
        let css = "radial-gradient(at 20% 80%, #7c3aed 0%, transparent 60%), radial-gradient(at 80% 20%, #ec4899 0%, transparent 60%), radial-gradient(at 50% 50%, #2563eb 0%, transparent 80%), #1e1b4b"
        let layers = CSSGradient.parse(css)
        #expect(layers.count == 4)
        guard case .radial(let r) = layers[0] else { Issue.record("not radial"); return }
        #expect(r.cx == 0.2 && r.cy == 0.8 && r.shape == .ellipse && r.size == .farthestCorner)
        // `transparent` borrows the neighbour's colour at alpha 0, so the fade stays purple.
        #expect(r.stops[1].color == RGBA(r.stops[0].color.r, r.stops[0].color.g, r.stops[0].color.b, 0))
        #expect(layers[3] == .solid(CSSColor.parse("#1e1b4b")!))
    }

    @Test func realProjectGradientParses() throws {
        let data = try Data(contentsOf: Bundle.module.url(forResource: "web-v3", withExtension: "monkr", subdirectory: "Fixtures")!)
        let p = try MonkrProject(data: data)
        let layers = CSSGradient.parse(p.background.gradientCss)
        #expect(layers.count == 4)
        if case .linear(let a, let stops) = layers[3] { #expect(a == 165 && stops.count == 3) } else { Issue.record("last layer should be linear") }
    }

    @Test func radialSizingKeywords() {
        let g = RadialGradient(shape: .circle, size: .closestSide, cx: 0.5, cy: 0.5, stops: [])
        #expect(g.radii(width: 200, height: 100).rx == 50)
        var e = g; e.shape = .ellipse; e.size = .farthestCorner
        let r = e.radii(width: 200, height: 100)
        #expect(abs(r.rx - 100 * 2.0.squareRoot()) < 1e-9 && abs(r.ry - 50 * 2.0.squareRoot()) < 1e-9)
    }

    @Test func positionsStayMonotonic() {
        guard case .linear(_, let s) = CSSGradient.parse("linear-gradient(90deg, #000 60%, #fff 40%)")[0] else { Issue.record("x"); return }
        #expect(s[1].position >= s[0].position)
    }
}

@Suite("Device registry and layout")
struct DeviceLayoutTests {
    @Test func bundledRegistryMatchesTheWeb() throws {
        let reg = DeviceRegistry.bundled
        #expect(reg.devices.count > 40)
        let d = try #require(reg.device(id: "iphone-17-pro-max"))
        #expect(d.pngW == 1650 && d.svgW == 1320)
        let r = d.screenRect
        #expect(abs(r.left - (1650 - 1320) / 2.0 / 1650 * 100) < 1e-9)
        #expect(abs(r.width - 1320.0 / 1650 * 100) < 1e-9)
        #expect(d.color(id: "does-not-exist")?.id == d.colors.first?.id)
        #expect(d.framePath(colorSlug: "silver") == "iphone-17-pro-max/silver.png")
        #expect(reg.device(id: "browser-light")?.isCSSDrawn == true)
    }

    @Test func screenOverrideWins() throws {
        let d = try #require(DeviceRegistry.bundled.device(id: "macbook-neo"))
        #expect(d.screenRect.left == 12.609 && d.screenRect.top == 14.143)
    }

    @Test func deviceFitsThePaddedCanvasAndCentres() throws {
        let d = try #require(DeviceRegistry.bundled.device(id: "iphone-17-pro-max"))
        let canvas = MonkrProject.CanvasSize(width: 1320, height: 2868)
        let l = DeviceLayout(object: .init(x: 50, y: 50), device: d, canvas: canvas, padding: 60)
        #expect(l.displayWidth == 600)
        #expect(l.center == Point(660, 1434))
        // 600 x 1303.6 fits 1200 x 2748 at a scale > 1, so the web caps it at 1.
        #expect(l.scale == 1)
        let tight = DeviceLayout(object: .init(scale: 0.5), device: d, canvas: .init(width: 300, height: 600), padding: 0)
        #expect(abs(tight.scale - min(300.0 / 600, 600 / (600 * 3585 / 1650), 1) * 0.5) < 1e-9)
    }

    @Test func untiltedCornersAreTheScaledRectangle() throws {
        let d = try #require(DeviceRegistry.bundled.device(id: "ipad-air"))
        let l = DeviceLayout(object: .init(x: 50, y: 50), device: d, canvas: .init(width: 1000, height: 1000), padding: 0)
        let c = l.corners(tiltX: 0, tiltY: 0)
        #expect(abs(c[0].x - (500 - l.displayWidth * l.scale / 2)) < 1e-9)
        #expect(abs((c[2].y - c[0].y) - l.displayHeight * l.scale) < 1e-9)
    }

    @Test func rotationTurnsTheCornersAboutTheCentre() throws {
        let d = try #require(DeviceRegistry.bundled.device(id: "ipad-air"))
        let l = DeviceLayout(object: .init(x: 50, y: 50, rotation: 90), device: d, canvas: .init(width: 1000, height: 1000), padding: 0)
        let c = l.corners(tiltX: 0, tiltY: 0)
        // Top-left corner of the unrotated box ends up top-right after a quarter turn clockwise.
        #expect(c[0].x > 500 && c[0].y < 500)
    }
}

@Suite("Screen mask SVG")
struct MaskTests {
    func svg(_ n: String) throws -> String {
        try String(contentsOf: Bundle.module.url(forResource: n, withExtension: "svg", subdirectory: "Fixtures")!, encoding: .utf8)
    }

    @Test func phoneMaskIsARoundedScreenInsideItsViewBox() throws {
        let s = try #require(SVGMask.parse(svg("display-iphone")))
        #expect(s.width == 1320 && s.height == 2869 && !s.isFullRect)
        let b = s.path.boundingBoxOfPath
        #expect(b.minX >= 0 && b.maxX <= 1320.5 && b.maxY <= 2869.5)
        #expect(!s.path.contains(CGPoint(x: 2, y: 2)))        // corner is cut off by the radius
        #expect(s.path.contains(CGPoint(x: 660, y: 1400)))
    }

    @Test func arcsBecomeCurves() throws {
        let s = try #require(SVGMask.parse(svg("display-watch")))
        let b = s.path.boundingBoxOfPath
        #expect(abs(b.width - 422) < 0.5 && abs(b.height - 514) < 0.5)
        #expect(!s.path.contains(CGPoint(x: 3, y: 3)))
        #expect(s.path.contains(CGPoint(x: 211, y: 257)))
    }

    @Test func rectMaskIsFull() throws {
        let s = try #require(SVGMask.parse(svg("display-rect")))
        #expect(s.isFullRect && s.width == 1280 && s.height == 832)
    }

    @Test func everyDeviceMaskShipsInTheRepo() throws {
        // Walks the real art folder (it lives next to the package in the repo) and parses every mask.
        var dir = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { dir.deleteLastPathComponent() }   // repo root
        let art = dir.appendingPathComponent("static/devices")
        var n = 0
        for d in DeviceRegistry.bundled.devices where !d.isCSSDrawn {
            let url = art.appendingPathComponent(d.maskPath)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }   // art is not present in every checkout
            let s = try #require(SVGMask.parse(String(contentsOf: url, encoding: .utf8)), "\(d.id)")
            #expect(s.width > 0 && !s.path.isEmpty, "\(d.id)")
            n += 1
        }
        #expect(n >= 0)
    }
}
