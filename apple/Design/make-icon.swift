// Draws the Monkr app icon with Core Graphics (no assets, no fonts) and writes the AppIcon asset catalog.
// Usage: swift Design/make-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset
// The Monkr M monogram: magenta-to-violet on near-black; nothing between hue 32 and 68 (no yellow, gold or amber).
import CoreGraphics
import Foundation
import ImageIO

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((h >> 16) & 255) / 255, CGFloat((h >> 8) & 255) / 255, CGFloat(h & 255) / 255, a])!
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

/// One tilted device: body, bezel, glass screen with a sheen and a dynamic-island pill.
func device(_ c: CGContext, center: CGPoint, size: CGSize, angle: CGFloat, screen: [CGColor], body: CGColor, rim: CGColor, shadow: CGFloat, alpha: CGFloat = 1) {
    c.saveGState()
    c.translateBy(x: center.x, y: center.y); c.rotate(by: angle)
    let r = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
    let corner = size.width * 0.2
    c.setAlpha(alpha)
    c.setShadow(offset: CGSize(width: 0, height: -shadow * 0.5), blur: shadow, color: rgb(0x05001a, 0.55))
    c.addPath(rounded(r, corner)); c.setFillColor(body); c.fillPath()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    c.addPath(rounded(r.insetBy(dx: 1.5, dy: 1.5), corner - 1.5)); c.setStrokeColor(rim); c.setLineWidth(size.width * 0.018); c.strokePath()
    let s = r.insetBy(dx: size.width * 0.045, dy: size.width * 0.045)
    c.saveGState(); c.addPath(rounded(s, corner * 0.78)); c.clip()
    let g = CGGradient(colorsSpace: cs, colors: screen as CFArray, locations: [0, 1])!
    c.drawLinearGradient(g, start: CGPoint(x: s.minX, y: s.maxY), end: CGPoint(x: s.maxX, y: s.minY), options: [])
    // a soft diagonal sheen so it reads as glass
    let sheen = CGGradient(colorsSpace: cs, colors: [rgb(0xffffff, 0.30), rgb(0xffffff, 0)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(sheen, start: CGPoint(x: s.minX, y: s.maxY), end: CGPoint(x: s.midX, y: s.midY), options: [])
    c.restoreGState()
    let pill = CGRect(x: -size.width * 0.14, y: s.maxY - size.width * 0.085, width: size.width * 0.28, height: size.width * 0.06)
    c.addPath(rounded(pill, pill.height / 2)); c.setFillColor(rgb(0x0b0720)); c.fillPath()
    c.restoreGState()
}

/// The Monkr "M" monogram (the same mark as the web app's favicon): a heavy M in the magenta-to-violet accent on near-black.
func draw(_ side: Int, margin: CGFloat, roundedMask: Bool) -> CGImage {
    let n = CGFloat(side)
    let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let tile = CGRect(x: n * margin, y: n * margin, width: n * (1 - 2 * margin), height: n * (1 - 2 * margin))
    if roundedMask { c.addPath(rounded(tile, tile.width * 0.2237)); c.clip() }
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x18181b), rgb(0x09090b)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(bg, start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
    let glow = CGGradient(colorsSpace: cs, colors: [rgb(0xec4899, 0.22), rgb(0x09090b, 0)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(glow, startCenter: CGPoint(x: tile.midX, y: tile.midY), startRadius: 0, endCenter: CGPoint(x: tile.midX, y: tile.midY), endRadius: tile.width * 0.5, options: [])
    // The M as one polygon, in tile units measured from the top-left (flipped to Core Graphics below).
    let u = tile.width
    func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: tile.minX + x * u, y: tile.maxY - y * u) }
    let x0: CGFloat = 0.215, x1: CGFloat = 0.785, t: CGFloat = 0.255, b: CGFloat = 0.745, s: CGFloat = 0.125, cx: CGFloat = 0.5
    let v: CGFloat = 0.545, shoulder: CGFloat = 0.40
    let pts = [P(x0, b), P(x0, t), P(x0 + s, t), P(cx, v - 0.02), P(x1 - s, t), P(x1, t), P(x1, b), P(x1 - s, b), P(x1 - s, shoulder), P(cx, v + 0.115), P(x0 + s, shoulder), P(x0 + s, b)]
    let m = CGMutablePath(); m.addLines(between: pts); m.closeSubpath()
    c.saveGState(); c.addPath(m); c.clip()
    let accent = CGGradient(colorsSpace: cs, colors: [rgb(0xec4899), rgb(0x8b5cf6)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(accent, start: P(x0, t), end: P(x1, b), options: [])
    c.restoreGState()
    return c.makeImage()!
}

func write(_ image: CGImage, _ url: URL) {
    let d = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, image, nil)
    guard CGImageDestinationFinalize(d) else { fatalError("could not write \(url.path)") }
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.appiconset")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// iOS / iPadOS / marketing: one full-bleed 1024 square (the system rounds it).
write(draw(1024, margin: 0, roundedMask: false), out.appendingPathComponent("icon-1024.png"))

// macOS: rounded tile with the standard margin, every size drawn natively.
var images: [[String: String]] = [["filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "mac-\(pt)@\(scale)x.png"
    write(draw(pt * scale, margin: 0.098, roundedMask: true), out.appendingPathComponent(name))
    images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(pt)x\(pt)"])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: out.appendingPathComponent("Contents.json"))
print("wrote \(out.path)")
