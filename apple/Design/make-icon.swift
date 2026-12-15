// Draws the Monkr app icon with Core Graphics (no assets, no fonts) and writes the AppIcon asset catalog.
// Usage: swift Design/make-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset
// Palette is deep indigo to violet with a cool teal rim light: nothing between hue 32 and 68 (no yellow, gold or amber).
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

func draw(_ side: Int, margin: CGFloat, roundedMask: Bool) -> CGImage {
    let n = CGFloat(side)
    let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let tile = CGRect(x: n * margin, y: n * margin, width: n * (1 - 2 * margin), height: n * (1 - 2 * margin))
    if roundedMask { c.addPath(rounded(tile, tile.width * 0.2237)); c.clip() }
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x1b0f4d), rgb(0x4a2a9c), rgb(0x7a3fd0)] as CFArray, locations: [0, 0.6, 1])!
    c.drawLinearGradient(bg, start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
    // cool teal bloom behind the devices
    let bloom = CGGradient(colorsSpace: cs, colors: [rgb(0x38d5e0, 0.38), rgb(0x38d5e0, 0)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(bloom, startCenter: CGPoint(x: tile.midX + tile.width * 0.08, y: tile.midY), startRadius: 0,
                         endCenter: CGPoint(x: tile.midX + tile.width * 0.08, y: tile.midY), endRadius: tile.width * 0.55, options: [])
    let u = tile.width
    let screenBack = [rgb(0x2a6ee0), rgb(0x56d8e8)]
    let screenFront = [rgb(0xff5d8f), rgb(0x8a5cff)]
    // back device (smaller, tilted the other way), then the front device
    device(c, center: CGPoint(x: tile.midX - u * 0.17, y: tile.midY + u * 0.04), size: CGSize(width: u * 0.31, height: u * 0.62),
           angle: 0.20, screen: screenBack, body: rgb(0x12102a), rim: rgb(0x7fe9f2, 0.9), shadow: u * 0.04, alpha: 0.96)
    device(c, center: CGPoint(x: tile.midX + u * 0.12, y: tile.midY - u * 0.02), size: CGSize(width: u * 0.38, height: u * 0.76),
           angle: -0.13, screen: screenFront, body: rgb(0x0e0c24), rim: rgb(0xc7b6ff, 0.95), shadow: u * 0.06)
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
