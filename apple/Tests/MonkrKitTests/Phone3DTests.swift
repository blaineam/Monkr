import Testing
import Foundation
import CoreGraphics
import CoreImage
import Metal
import simd
@testable import MonkrKit

private let hasGPU = MTLCreateSystemDefaultDevice() != nil

@Suite("3D phones")
struct Phone3DTests {
    static let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../static/devices").standardizedFileURL
    let library = PhoneModelLibrary.bundled

    func scene(_ device: String, _ color: String, tilt: (Double, Double) = (0, 0), body: PhoneBody? = .device, shot: Data? = nil, reflections: Double = 0) -> MonkrProject {
        var o = MonkrProject.SceneObject(id: "o", deviceId: device, deviceColorId: color)
        o.shadow.enabled = false; o.tiltX = tilt.0; o.tiltY = tilt.1
        o.model3d = body.map { .init(body: $0, reflections: reflections) }
        o.screenshotUrl = Synthetic.dataURL(shot ?? Synthetic.solidPNG(width: 60, height: 130, RGBA(1, 0, 0)))
        return MonkrProject(background: .init(type: "transparent"), canvasSize: .init(width: 700, height: 1400), padding: 0, sceneObjects: [o])
    }

    /// Overlap of two pictures' coverage, 0...1.
    func overlap(_ a: Pixels, _ b: Pixels, _ inside: ((r: Int, g: Int, b: Int, a: Int)) -> Bool) -> Double {
        var both = 0, either = 0
        for y in stride(from: 0, to: a.h, by: 2) { for x in stride(from: 0, to: a.w, by: 2) {
            let p = inside(a.at(x, y)), q = inside(b.at(x, y))
            if p && q { both += 1 }; if p || q { either += 1 }
        } }
        return either == 0 ? 0 : Double(both) / Double(either)
    }

    // MARK: Data

    @Test func theRecentIPhonesHaveTheirOwnBodyAndEveryPhoneHasANeutralOne() {
        for id in ["iphone-18-pro", "iphone-18-pro-max", "iphone-17-pro", "iphone-17-pro-max", "iphone-17", "iphone-17-air"] {
            #expect(library.bodies(for: id) == [.device, .neutral], "\(id)")
        }
        for d in DeviceRegistry.bundled.devices where d.category == "phone" && !d.id.contains("duo") {
            #expect(library.model(for: d.id, body: .neutral) != nil, "\(d.id)")
        }
        #expect(library.model(for: "iphone-15", body: .device)?.body == .neutral)
        #expect(library.model(for: "ipad-pro-13", body: .device) == nil)
    }

    @Test func everyColourOfADetailedPhoneHasItsOwnFinish() {
        for m in library.models where m.body == .device {
            let d = DeviceRegistry.bundled.device(id: m.device)!
            for c in d.colors { #expect(library.index.finishes[d.id]?[c.slug] != nil, "\(d.id) \(c.slug)") }
            #expect(abs(m.artAspect - d.pngH / d.pngW) < 0.0015, "\(d.id)")
        }
    }

    @Test func uniformsMatchTheMetalLayout() {
        #expect(MemoryLayout<PhoneRenderer.Uniforms>.stride == 192)
        #expect(MemoryLayout<PhoneRenderer.Uniforms>.offset(of: \.offset) == 128)
        #expect(MemoryLayout<PhoneRenderer.Uniforms>.offset(of: \.unit) == 160)
    }

    @Test func theSettingSurvivesAFileRoundTripAndIsAbsentByDefault() throws {
        var p = scene("iphone-18-pro", "burgundy", body: .neutral, reflections: 0.6)
        p.sceneObjects[0].model3d?.extras = ["later": .bool(true)]
        let back = try MonkrProject(data: p.encoded())
        #expect(back.sceneObjects[0].model3d == p.sceneObjects[0].model3d)
        let plain = String(decoding: try scene("iphone-18-pro", "burgundy", body: nil).encoded(), as: UTF8.self)
        #expect(!plain.contains("model3d"))
    }

    @Test func onlyExportingA3DPhoneNeedsTheUpgrade() {
        #expect(ExportPolicy.required(for: scene("iphone-18-pro", "black")) == [.device3D])
        #expect(ExportPolicy.required(for: scene("iphone-18-pro", "black", body: nil)).isEmpty)
        var off = scene("iphone-18-pro", "black"); off.sceneObjects[0].model3d?.enabled = false
        #expect(ExportPolicy.required(for: off).isEmpty)
        #expect(ExportPolicy.required(for: scene("ipad-pro-13", "silver")).isEmpty)          // no 3D model: drawn flat, so free
    }

    @Test func spinsAreOfferedOnlyFor3DPhones() throws {
        #expect(Animation.available(for: scene("iphone-18-pro", "black")).map(\.id).contains("turntable"))
        #expect(!Animation.available(for: scene("iphone-18-pro", "black", body: nil)).map(\.id).contains("turntable"))
        let tracks = try Animation.sequenceTracks([.init(preset: "turntable", start: 0, end: 5000)], objectIDs: ["o"])
        #expect(Animation.value(of: tracks[0], at: 5000) == 360)
    }

    // MARK: Pictures

    @Test(.enabled(if: hasGPU), arguments: ["iphone-18-pro", "iphone-17-pro-max", "iphone-17", "iphone-17-air", "iphone-15"])
    func squareOnItSitsExactlyWhereTheFlatFrameSits(id: String) throws {
        let color = DeviceRegistry.bundled.device(id: id)!.colors[0].id
        let r = MonkrRenderer(art: DirectoryArtSource(root: Self.art))
        let flat = try r.pixels(scene(id, color, body: nil)), solid = try r.pixels(scene(id, color))
        #expect(r.warnings.isEmpty, "\(r.warnings)")
        #expect(overlap(flat, solid) { $0.a > 127 } > 0.97)
        #expect(overlap(flat, solid) { $0.a > 127 && $0.r > 200 && $0.g < 60 } > 0.975)      // the screen
    }

    @Test(.enabled(if: hasGPU)) func turnedItFollowsTheSameLensAsTheFlatFrame() throws {
        let r = MonkrRenderer(art: DirectoryArtSource(root: Self.art))
        let flat = try r.pixels(scene("iphone-18-pro", "silver", tilt: (10, -30), body: nil)), solid = try r.pixels(scene("iphone-18-pro", "silver", tilt: (10, -30)))
        #expect(overlap(flat, solid) { $0.a > 127 && $0.r > 200 && $0.g < 60 } > 0.88)
    }

    /// The flat frame turns about its face and the 3D phone about its middle, so turned pictures differ by a few pixels;
    /// the lens and the turning order themselves must be the same.
    @Test func itTurnsInTheSameOrderAsTheFlatFrame() {
        let t = PhoneRenderer.turn(tiltX: 14, tiltY: -37)
        for (x, y, z) in [(100.0, -240.0, 0.0), (-80, 300, 35), (0, 0, -20)] {
            let p = t * SIMD3(x, y, z), w = 1 - p.z / Camera.perspective
            let q = Camera.project(Point(x, y), z: z, tiltX: 14, tiltY: -37)
            #expect(abs(p.x / w - q.x) < 1e-9 && abs(p.y / w - q.y) < 1e-9)
        }
    }

    @Test(.enabled(if: hasGPU)) func theScreenKeepsTheScreenshotsColoursTheRightWayUp() throws {
        let ctx = BackgroundPainter.bitmap(width: 120, height: 260)                          // y-up: green on top, orange below
        ctx.setFillColor(CGColor(srgbRed: 0.2, green: 0.6, blue: 0.4, alpha: 1)); ctx.fill(CGRect(x: 0, y: 130, width: 120, height: 130))
        ctx.setFillColor(CGColor(srgbRed: 0.8, green: 0.4, blue: 0.2, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 130))
        let shot = Synthetic.png(ctx.makeImage()!)
        let r = MonkrRenderer(art: DirectoryArtSource(root: Self.art))
        let front = try r.pixels(scene("iphone-18-pro", "black", shot: shot, reflections: 1))
        let up = front.at(350, 450), down = front.at(350, 950)
        #expect(abs(up.r - 51) <= 2 && abs(up.g - 153) <= 2 && abs(up.b - 102) <= 2, "\(up)")
        #expect(abs(down.r - 204) <= 2 && abs(down.g - 102) <= 2 && abs(down.b - 51) <= 2, "\(down)")
        let back = try r.pixels(scene("iphone-18-pro", "black", tilt: (0, 180), shot: shot))
        let b = back.at(350, 900)
        #expect(b.a == 255 && abs(b.r - b.g) < 30 && b.r < 120, "the back hides the screen: \(b)")
    }

    @Test(.enabled(if: hasGPU)) func aPhoneOutOfViewDrawsNothing() throws {
        var p = scene("iphone-18-pro", "black"); p.sceneObjects[0].x = 900
        #expect(try MonkrRenderer(art: DirectoryArtSource(root: Self.art)).pixels(p).at(350, 700).a == 0)
    }

    @Test(.enabled(if: hasGPU)) func neutralShowsNoCutOut() throws {
        let r = MonkrRenderer(art: DirectoryArtSource(root: Self.art))
        let own = try r.pixels(scene("iphone-18-pro", "black")), neutral = try r.pixels(scene("iphone-18-pro", "black", body: .neutral))
        let y = Int(700 - 613.0 + 613.0 * 2 * (69.0 + 97) / 2760)                            // the middle of the camera cut-out
        #expect(own.at(330, y).r < 40)
        #expect(neutral.at(330, y).r > 200)
    }
}
