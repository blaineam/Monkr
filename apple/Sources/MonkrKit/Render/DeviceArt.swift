import Foundation
import CoreGraphics
import ImageIO

/// Where device frame PNGs and screen-mask SVGs come from. The app bundles `static/devices`; tests and the
/// command-line tool point at a folder.
public protocol DeviceArtSource: Sendable {
    func frameImage(device: DeviceMeta, colorSlug: String) -> CGImage?
    func maskSVG(device: DeviceMeta) -> String?
}

public struct DirectoryArtSource: DeviceArtSource {
    public let root: URL
    public init(root: URL) { self.root = root }

    public func frameImage(device: DeviceMeta, colorSlug: String) -> CGImage? {
        let url = root.appendingPathComponent(device.framePath(colorSlug: colorSlug))
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    public func maskSVG(device: DeviceMeta) -> String? {
        try? String(contentsOf: root.appendingPathComponent(device.maskPath), encoding: .utf8)
    }
}

enum ImageData {
    /// Decodes a `data:` URL (base64) or returns nil.
    static func dataURLBytes(_ s: String) -> Data? {
        guard s.hasPrefix("data:"), let comma = s.firstIndex(of: ",") else { return nil }
        let header = s[s.startIndex..<comma]
        let body = String(s[s.index(after: comma)...])
        if header.contains(";base64") { return Data(base64Encoded: body, options: .ignoreUnknownCharacters) }
        return body.removingPercentEncoding.map { Data($0.utf8) }
    }

    static func cgImage(from data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 16384]
        // The thumbnail path applies EXIF orientation; fall back to the raw image if it fails.
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) ?? CGImageSourceCreateImageAtIndex(src, 0, nil)
    }
}
