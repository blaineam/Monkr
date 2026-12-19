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

    /// Web `supportsBodyDepth`: modern iPhones and the fold-style phones get a thick body.
    public var supportsBodyDepth: Bool {
        category == "phone" && id.range(of: #"^iphone-(\d|duo-)"#, options: .regularExpression) != nil
    }

    /// The finish of the band, sampled from the artwork (web `iphoneFinishColors`).
    public func bodyColor(colorID: String) -> String {
        let slug = color(id: colorID)?.slug ?? colors.first?.slug ?? ""
        return Self.finishColors["\(year)-\(slug)"] ?? Self.finishColors[slug] ?? "#3a3c40"
    }

    static let finishColors: [String: String] = [
        "black": "#343134", "black-titanium": "#383838", "blue": "#c0cdd2", "2022-blue": "#99a5b5", "burgundy": "#74484f",
        "cloud-white": "#d1d1d1", "cosmic-orange": "#e88a59", "dark-blue": "#424e63", "deep-blue": "#4b5265", "glacier": "#b4c2d5",
        "gold": "#ab9978", "gold-titanium": "#b39886", "green": "#b1bbac", "lavender": "#bdb4c8", "light-gold": "#d3c7b1",
        "midnight": "#30363c", "mist-blue": "#99a9c3", "natural-titanium": "#9c9690", "pink": "#b97ba2", "2023-pink": "#dabbbf",
        "purple": "#ada2b2", "red": "#c11025", "sage": "#99a982", "silver": "#c0c0c0", "sky-blue": "#b6c4d0",
        "space-black": "#38383d", "starlight": "#d2ccc4", "teal": "#65878b", "ultramarine": "#6375b1", "white": "#bdbdbb",
        "white-titanium": "#c7c3bc", "yellow": "#cbc4a4", "night-sky": "#56678a", "star-white": "#c9c6bf"]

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
