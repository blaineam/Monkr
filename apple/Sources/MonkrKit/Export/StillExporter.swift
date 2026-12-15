import Foundation
import CoreImage
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum StillFormat: String, Sendable { case png, jpg }

/// Still image export: PNG (alpha kept) or JPEG (flattened on black, quality 0.95, as the web exporter does).
public struct StillExporter {
    public let renderer: MonkrRenderer
    public init(renderer: MonkrRenderer) { self.renderer = renderer }

    public func cgImage(_ project: MonkrProject, scale: Int, flattenOnBlack: Bool) throws -> CGImage {
        var image = try renderer.render(project, scale: Double(scale))
        if flattenOnBlack { image = image.composited(over: CIImage(color: .black).cropped(to: image.extent)) }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let cg = renderer.context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: space) else { throw RenderError.emptyCanvas }
        return cg
    }

    public func data(_ project: MonkrProject, format: StillFormat, scale: Int) throws -> Data {
        var cg = try cgImage(project, scale: scale, flattenOnBlack: format == .jpg)
        if format == .png, project.exportConfig.trimTransparent == true, let t = Self.trimTransparent(cg) { cg = t }
        let out = NSMutableData()
        let type = (format == .png ? UTType.png : UTType.jpeg).identifier as CFString
        guard let dest = CGImageDestinationCreateWithData(out, type, 1, nil) else { throw RenderError.emptyCanvas }
        let props: [CFString: Any] = format == .jpg ? [kCGImageDestinationLossyCompressionQuality: 0.95] : [:]
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw RenderError.emptyCanvas }
        return out as Data
    }

    /// Crops to the bounding box of every pixel with non-zero alpha (the web "Trim transparent edges").
    /// An image with no visible pixels comes back as nil (caller keeps the full frame).
    public static func trimTransparent(_ img: CGImage) -> CGImage? {
        let w = img.width, h = img.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let buf = ctx.data else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = buf.assumingMemoryBound(to: UInt8.self)
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] != 0 {
            if x < minX { minX = x }; if x > maxX { maxX = x }; if y < minY { minY = y }; if y > maxY { maxY = y }
        } }
        guard maxX >= 0 else { return nil }
        if minX == 0 && minY == 0 && maxX == w - 1 && maxY == h - 1 { return img }
        // The bitmap's row 0 is the top of the image, as is CGImage.cropping's origin.
        return img.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }
}
