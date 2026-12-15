import Foundation
import CoreGraphics
import CoreImage
import ImageIO
import UniformTypeIdentifiers
@testable import MonkrKit

/// A hermetic stand-in device: 200x400 art, dark 20/20 px bezel, rounded screen hole, no real art needed.
enum Synthetic {
    static let device = DeviceMeta(id: "test-phone", name: "Test Phone", category: "phone", slug: "test-phone",
                                   pngW: 200, pngH: 400, svgW: 160, svgH: 360, year: 2026, screenLeft: nil, screenTop: nil,
                                   colors: [.init(id: "ink", name: "Ink", slug: "ink")])
    static let registry = DeviceRegistry(devices: [device])
    static let frameColor = RGBA(0.1, 0.1, 0.12)

    static func png(_ cg: CGImage) -> Data {
        let d = NSMutableData()
        let dest = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cg, nil); CGImageDestinationFinalize(dest)
        return d as Data
    }

    static func solidPNG(width: Int, height: Int, _ c: RGBA) -> Data {
        let ctx = BackgroundPainter.bitmap(width: width, height: height)
        ctx.setFillColor(BackgroundPainter.cg(c)); ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return png(ctx.makeImage()!)
    }

    /// A scene object with the shadow off (the model default is on), so tests see only what they ask for.
    static func obj() -> MonkrProject.SceneObject {
        var o = MonkrProject.SceneObject(id: "o", deviceId: "test-phone", deviceColorId: "ink"); o.shadow.enabled = false; return o
    }

    static func dataURL(_ png: Data) -> String { "data:image/png;base64," + png.base64EncodedString() }

    /// Frame art: opaque bezel everywhere except the rounded screen opening (x 20..180, y 20..380 from the top).
    static func artFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("monkr-art-\(UUID().uuidString)/test-phone")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ctx = BackgroundPainter.bitmap(width: 200, height: 400)
        ctx.setFillColor(BackgroundPainter.cg(frameColor)); ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 400))
        ctx.setBlendMode(.clear)
        ctx.addRect(CGRect(x: 20, y: 20, width: 160, height: 360))      // sharp hole: the mask does the rounding
        ctx.fillPath()
        try png(ctx.makeImage()!).write(to: dir.appendingPathComponent("ink.png"))
        let svg = #"<svg width="160" height="360" viewBox="0 0 160 360" xmlns="http://www.w3.org/2000/svg"><path d="M 40,0 H 120 A 40,40 0 0 1 160,40 V 320 A 40,40 0 0 1 120,360 H 40 A 40,40 0 0 1 0,320 V 40 A 40,40 0 0 1 40,0 Z" fill="white"/></svg>"#
        try svg.write(to: dir.appendingPathComponent("display.svg"), atomically: true, encoding: .utf8)
        return dir.deletingLastPathComponent()
    }

    static func renderer() throws -> MonkrRenderer {
        MonkrRenderer(registry: registry, art: DirectoryArtSource(root: try artFolder()))
    }

    static func project(background: MonkrProject.Background = .init(type: "solid", solidColor: "#0000ff"),
                        object: MonkrProject.SceneObject? = nil, canvas: (Double, Double) = (400, 800)) -> MonkrProject {
        var o = object ?? obj()
        if o.screenshotUrl == nil { o.screenshotUrl = dataURL(solidPNG(width: 100, height: 200, RGBA(1, 0, 0))) }
        return MonkrProject(background: background, canvasSize: .init(width: canvas.0, height: canvas.1), padding: 0, sceneObjects: [o])
    }
}

/// Top-down RGBA8 pixels of a rendered image.
struct Pixels {
    let w: Int, h: Int, data: [UInt8]
    init(_ cg: CGImage) {
        let w = cg.width, h = cg.height
        self.w = w; self.h = h
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        data = buf
    }
    /// (r, g, b, a) 0...255 at canvas pixel (x, y from the top).
    func at(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * w + x) * 4
        return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]), Int(data[i + 3]))
    }
}

extension MonkrRenderer {
    func pixels(_ p: MonkrProject, scale: Int = 1) throws -> Pixels {
        Pixels(try StillExporter(renderer: self).cgImage(p, scale: scale, flattenOnBlack: false))
    }
}
