import Foundation

/// A device frame: mirrors the web `DeviceMeta`. Loaded from `devices.json`, which
/// `tools/export-devices.mjs` generates from the web registry (a test fails on drift).
public struct DeviceMeta: Codable, Equatable, Sendable, Identifiable {
    public struct Color: Codable, Equatable, Sendable { public var id: String, name: String, slug: String }
    public var id: String, name: String, category: String, slug: String
    public var pngW: Double, pngH: Double, svgW: Double, svgH: Double
    public var year: Int
    public var screenLeft: Double?, screenTop: Double?
    public var colors: [Color]

    /// Frame art for the CSS-drawn devices (TV, browser) does not exist; they are drawn, not loaded.
    public var isCSSDrawn: Bool { slug == "_css" }

    /// Where the screen sits inside the frame art, as percentages (web `getScreenRect`).
    public var screenRect: (left: Double, top: Double, width: Double, height: Double) {
        (screenLeft ?? (pngW - svgW) / 2 / pngW * 100, screenTop ?? (pngH - svgH) / 2 / pngH * 100,
         svgW / pngW * 100, svgH / pngH * 100)
    }

    /// The colour a project asks for, or the first one (web `getDeviceColor`).
    public func color(id: String) -> Color? { colors.first { $0.id == id } ?? colors.first }

    /// Frame PNG and mask SVG paths relative to the device art root (`static/devices`).
    public func framePath(colorSlug: String) -> String { "\(slug)/\(colorSlug).png" }
    public var maskPath: String { "\(slug)/display.svg" }
}

public struct DeviceRegistry: Sendable {
    public let devices: [DeviceMeta]
    public init(devices: [DeviceMeta]) { self.devices = devices }

    public static func load(json: Data) throws -> DeviceRegistry {
        struct File: Decodable { var devices: [DeviceMeta] }
        return DeviceRegistry(devices: try JSONDecoder().decode(File.self, from: json).devices)
    }

    /// The registry bundled with the package.
    public static let bundled: DeviceRegistry = {
        let url = Bundle.module.url(forResource: "devices", withExtension: "json")!
        return try! load(json: Data(contentsOf: url))
    }()

    public func device(id: String) -> DeviceMeta? { devices.first { $0.id == id } }
}
