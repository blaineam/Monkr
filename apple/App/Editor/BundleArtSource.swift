import Foundation
import CoreGraphics
import ImageIO
import MonkrKit

/// Device frame art shipped in the app bundle (`devices/`, a folder reference to static/devices).
struct BundleArtSource: DeviceArtSource {
    let inner: DirectoryArtSource
    init?(bundle: Bundle = .main) {
        guard let root = bundle.resourceURL?.appendingPathComponent("devices"),
              FileManager.default.fileExists(atPath: root.path) else { return nil }
        inner = DirectoryArtSource(root: root)
    }
    func frameImage(device: DeviceMeta, colorSlug: String) -> CGImage? { inner.frameImage(device: device, colorSlug: colorSlug) }
    func maskSVG(device: DeviceMeta) -> String? { inner.maskSVG(device: device) }
}

/// What the editor shows when the art folder is missing (a broken build), instead of crashing.
struct MissingArtSource: DeviceArtSource {
    func frameImage(device: DeviceMeta, colorSlug: String) -> CGImage? { nil }
    func maskSVG(device: DeviceMeta) -> String? { nil }
}
