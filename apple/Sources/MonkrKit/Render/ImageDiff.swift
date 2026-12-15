import Foundation
import CoreGraphics
import ImageIO

/// Pixel comparison for golden-image parity tests (native render vs the web renderer's output).
public enum ImageDiff {
    public struct Result: Equatable, Sendable {
        public var sameSize: Bool
        /// Mean absolute difference over all RGBA channels, 0...255.
        public var meanAbs: Double
        /// Fraction of pixels whose worst channel differs by more than 8 / 32 (0...1).
        public var over8: Double, over32: Double
    }

    public static func rgba(_ img: CGImage) -> [UInt8] {
        let w = img.width, h = img.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return buf
    }

    public static func compare(_ a: CGImage, _ b: CGImage) -> Result {
        guard a.width == b.width, a.height == b.height else { return Result(sameSize: false, meanAbs: 255, over8: 1, over32: 1) }
        let pa = rgba(a), pb = rgba(b)
        var sum = 0, n8 = 0, n32 = 0
        for p in 0..<(a.width * a.height) {
            var worst = 0
            for c in 0..<4 { let d = abs(Int(pa[p * 4 + c]) - Int(pb[p * 4 + c])); sum += d; worst = max(worst, d) }
            if worst > 8 { n8 += 1 }; if worst > 32 { n32 += 1 }
        }
        let px = Double(a.width * a.height)
        return Result(sameSize: true, meanAbs: Double(sum) / (px * 4), over8: Double(n8) / px, over32: Double(n32) / px)
    }

    public static func load(_ url: URL) -> CGImage? {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, nil)
    }
}
