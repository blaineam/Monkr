import Foundation
import CoreGraphics

/// Paints a project's CSS-style background into a bitmap, the way a browser would: layers are drawn bottom to
/// top (CSS lists the topmost first), in sRGB with straight-alpha stops.
enum BackgroundPainter {
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    static func cg(_ c: RGBA) -> CGColor { CGColor(colorSpace: srgb, components: [c.r, c.g, c.b, c.a])! }

    static func bitmap(width: Int, height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    /// `layers` is in CSS order (topmost first). The context is flipped so geometry uses CSS y-down pixels.
    static func paint(layers: [CSSBackgroundLayer], width: Int, height: Int) -> CGImage {
        let ctx = bitmap(width: width, height: height)
        ctx.translateBy(x: 0, y: CGFloat(height)); ctx.scaleBy(x: 1, y: -1)
        let w = Double(width), h = Double(height)
        for layer in layers.reversed() {
            switch layer {
            case .solid(let c):
                ctx.setFillColor(cg(c)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            case .linear(let angle, let stops):
                let t = angle * .pi / 180
                let len = abs(w * sin(t)) + abs(h * cos(t))
                let dir = CGPoint(x: sin(t), y: -cos(t)), c = CGPoint(x: w / 2, y: h / 2)
                let p0 = CGPoint(x: c.x - dir.x * len / 2, y: c.y - dir.y * len / 2)
                let p1 = CGPoint(x: c.x + dir.x * len / 2, y: c.y + dir.y * len / 2)
                guard let g = gradient(stops) else { continue }
                ctx.drawLinearGradient(g, start: p0, end: p1, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            case .radial(let r):
                guard let g = gradient(r.stops) else { continue }
                let (rx, ry) = r.radii(width: w, height: h)
                guard rx > 0, ry > 0 else { continue }
                ctx.saveGState()
                ctx.translateBy(x: r.cx * w, y: r.cy * h)
                ctx.scaleBy(x: 1, y: ry / rx)
                ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx, options: [.drawsAfterEndLocation])
                ctx.restoreGState()
            }
        }
        return ctx.makeImage()!
    }

    static func gradient(_ stops: [GradientStop]) -> CGGradient? {
        CGGradient(colorsSpace: srgb, colors: stops.map { cg($0.color) } as CFArray, locations: stops.map { CGFloat($0.position) })
    }
}
