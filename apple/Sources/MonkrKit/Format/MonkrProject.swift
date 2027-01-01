import Foundation

/// A `.monkr` project: the same JSON the web editor writes (`version: 3`). Decoding is as forgiving as
/// the web loader (every field optional, defaults filled in) and unknown keys survive a round trip, so
/// the web app, the CLI and the native app can all open each other's files.
public struct MonkrProject: Equatable, Sendable {
    public var version: Int
    public var background: Background
    public var canvasSize: CanvasSize
    public var padding: Double
    public var exportConfig: ExportConfig
    /// Deprecated single text overlay and the text blocks; kept as JSON (the renderer reads them through `TextStyle`).
    public var textOverlay: JSONValue?
    public var textBlocks: [JSONValue]
    public var sceneObjects: [SceneObject]
    public var extras: [String: JSONValue]

    public static let currentVersion = 3

    public init(version: Int = currentVersion, background: Background = .init(), canvasSize: CanvasSize = .init(),
                padding: Double = 60, exportConfig: ExportConfig = .init(), textOverlay: JSONValue? = nil,
                textBlocks: [JSONValue] = [], sceneObjects: [SceneObject] = [], extras: [String: JSONValue] = [:]) {
        self.version = version; self.background = background; self.canvasSize = canvasSize; self.padding = padding
        self.exportConfig = exportConfig; self.textOverlay = textOverlay; self.textBlocks = textBlocks
        self.sceneObjects = sceneObjects; self.extras = extras
    }

    public struct Background: Equatable, Sendable {
        public var type: String            // solid | gradient | image | transparent | magic
        public var solidColor: String
        public var gradientCss: String
        public var gradientName: String
        /// Usually a `data:` URL when the project is saved.
        public var imageUrl: String?
        public var extras: [String: JSONValue]
        public init(type: String = "gradient", solidColor: String = "#1e1b4b",
                    gradientCss: String = "linear-gradient(135deg, #1e1b4b, #7c3aed)", gradientName: String = "",
                    imageUrl: String? = nil, extras: [String: JSONValue] = [:]) {
            self.type = type; self.solidColor = solidColor; self.gradientCss = gradientCss
            self.gradientName = gradientName; self.imageUrl = imageUrl; self.extras = extras
        }
    }

    public struct CanvasSize: Equatable, Sendable {
        public var width: Double, height: Double
        public var presetName: String
        public init(width: Double = 1320, height: Double = 2868, presetName: String = "Custom") {
            self.width = width; self.height = height; self.presetName = presetName
        }
    }

    public struct ExportConfig: Equatable, Sendable {
        public var scale: Int
        public var format: String          // png | jpg
        public var trimTransparent: Bool?
        public init(scale: Int = 1, format: String = "png", trimTransparent: Bool? = nil) {
            self.scale = scale; self.format = format; self.trimTransparent = trimTransparent
        }
    }

    public struct Shadow: Equatable, Sendable {
        public var enabled: Bool
        public var color: String
        public var opacity: Double?
        public var blur: Double, spread: Double, offsetX: Double, offsetY: Double
        public init(enabled: Bool = true, color: String = "rgba(0, 0, 0, 0.4)", opacity: Double? = nil,
                    blur: Double = 60, spread: Double = 0, offsetX: Double = 0, offsetY: Double = 24) {
            self.enabled = enabled; self.color = color; self.opacity = opacity
            self.blur = blur; self.spread = spread; self.offsetX = offsetX; self.offsetY = offsetY
        }
    }

    public struct Glow: Equatable, Sendable {
        public var enabled: Bool
        public var color: String
        public var blur: Double, spread: Double
        public init(enabled: Bool = false, color: String = "rgba(255,255,255,0.6)", blur: Double = 20, spread: Double = 2) {
            self.enabled = enabled; self.color = color; self.blur = blur; self.spread = spread
        }
    }

    /// Draws the device as a real 3D phone (native only). The web editor ignores the key and shows the flat frame.
    public struct Model3D: Equatable, Sendable {
        public var enabled: Bool
        public var body: PhoneBody
        /// Strength of the reflections on the front glass, 0...1. The screenshot's own colours never change.
        public var reflections: Double
        public var extras: [String: JSONValue]
        public init(enabled: Bool = true, body: PhoneBody = .device, reflections: Double = 0.35, extras: [String: JSONValue] = [:]) {
            self.enabled = enabled; self.body = body; self.reflections = reflections; self.extras = extras
        }
    }

    public struct ExtraScreenshot: Equatable, Sendable {
        public var url: String
        public init(url: String) { self.url = url }
    }

    public struct SceneObject: Equatable, Sendable {
        public var id: String
        public var deviceId: String
        public var deviceColorId: String
        public var screenshotUrl: String?
        public var extraScreenshots: [ExtraScreenshot]
        /// Percent of the canvas (0-100).
        public var x: Double, y: Double
        public var scale: Double, rotation: Double, tiltX: Double, tiltY: Double
        public var shadow: Shadow
        public var frameStyle: String      // default | outline | none
        public var bodyDepth: Double?
        public var borderRadius: Double
        public var glow: Glow
        public var model3d: Model3D?
        public var extras: [String: JSONValue]
        public init(id: String = UUID().uuidString, deviceId: String = "iphone-16-pro", deviceColorId: String = "natural-titanium",
                    screenshotUrl: String? = nil, extraScreenshots: [ExtraScreenshot] = [], x: Double = 50, y: Double = 50,
                    scale: Double = 1, rotation: Double = 0, tiltX: Double = 0, tiltY: Double = 0, shadow: Shadow = .init(),
                    frameStyle: String = "default", bodyDepth: Double? = nil, borderRadius: Double = 16,
                    glow: Glow = .init(), model3d: Model3D? = nil, extras: [String: JSONValue] = [:]) {
            self.id = id; self.deviceId = deviceId; self.deviceColorId = deviceColorId; self.screenshotUrl = screenshotUrl
            self.extraScreenshots = extraScreenshots; self.x = x; self.y = y; self.scale = scale; self.rotation = rotation
            self.tiltX = tiltX; self.tiltY = tiltY; self.shadow = shadow; self.frameStyle = frameStyle
            self.bodyDepth = bodyDepth; self.borderRadius = borderRadius; self.glow = glow; self.model3d = model3d; self.extras = extras
        }
    }
}

// MARK: - Reading and writing

public enum MonkrFormatError: Error, Equatable { case notAProject, invalidVersion }

extension MonkrProject {
    public init(data: Data) throws {
        guard let root = (try? JSONDecoder().decode(JSONValue.self, from: data))?.object else { throw MonkrFormatError.notAProject }
        // The web loader rejects a missing or zero version.
        guard let v = root["version"]?.double, v != 0 else { throw MonkrFormatError.invalidVersion }
        self.init(root: root, version: Int(exactly: v.rounded(.towardZero)) ?? Self.currentVersion)
    }

    public func encoded(pretty: Bool = true) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        return try enc.encode(JSONValue.object(root))
    }

    static let ownKeys: Set<String> = ["version", "background", "canvasSize", "padding", "exportConfig", "textOverlay", "textBlocks", "sceneObjects"]

    /// Canvas sides a file can ask for, in px: twice what the editor offers, and still a picture that can be drawn.
    static let canvasSides = 1.0...16_384.0

    init(root r: [String: JSONValue], version: Int) {
        let cs = r.obj("canvasSize"), ec = r.obj("exportConfig")
        self.init(
            version: version,
            background: Background(r.obj("background")),
            canvasSize: CanvasSize(width: cs.double("width", 1320).kept(in: Self.canvasSides), height: cs.double("height", 2868).kept(in: Self.canvasSides), presetName: cs.string("presetName", "Custom")),
            padding: r.double("padding", 60),
            exportConfig: ExportConfig(scale: Int(ec.double("scale", 1).kept(in: 1...4)), format: ec.string("format", "png"),
                                       trimTransparent: ec["trimTransparent"]?.bool),
            textOverlay: r["textOverlay"], textBlocks: r["textBlocks"]?.array ?? [],
            sceneObjects: (r["sceneObjects"]?.array ?? []).map { SceneObject($0.object ?? [:]) },
            extras: r.without(Self.ownKeys))
    }

    var root: [String: JSONValue] {
        var o = extras
        o["version"] = .number(Double(version))
        o["background"] = .object(background.json)
        o["canvasSize"] = .object(["width": .number(canvasSize.width), "height": .number(canvasSize.height), "presetName": .string(canvasSize.presetName)])
        o["padding"] = .number(padding)
        var ec: [String: JSONValue] = ["scale": .number(Double(exportConfig.scale)), "format": .string(exportConfig.format)]
        if let t = exportConfig.trimTransparent { ec["trimTransparent"] = .bool(t) }
        o["exportConfig"] = .object(ec)
        if let textOverlay { o["textOverlay"] = textOverlay }
        o["textBlocks"] = .array(textBlocks)
        o["sceneObjects"] = .array(sceneObjects.map { .object($0.json) })
        return o
    }
}

private extension Double {
    /// The nearest value in `range`; its lower end for something that is not a number.
    func kept(in range: ClosedRange<Double>) -> Double { isNaN ? range.lowerBound : min(max(self, range.lowerBound), range.upperBound) }
}

extension MonkrProject.Background {
    init(_ d: [String: JSONValue]) {
        self.init(type: d.string("type", "gradient"), solidColor: d.string("solidColor", "#1e1b4b"),
                  gradientCss: d.string("gradientCss", "linear-gradient(135deg, #1e1b4b, #7c3aed)"),
                  gradientName: d.string("gradientName", ""), imageUrl: d.optString("imageUrl"),
                  extras: d.without(["type", "solidColor", "gradientCss", "gradientName", "imageUrl"]))
    }
    var json: [String: JSONValue] {
        var o = extras
        o["type"] = .string(type); o["solidColor"] = .string(solidColor); o["gradientCss"] = .string(gradientCss)
        o["gradientName"] = .string(gradientName); o["imageUrl"] = imageUrl.map { .string($0) } ?? .null
        return o
    }
}

extension MonkrProject.SceneObject {
    static let ownKeys: Set<String> = ["id", "deviceId", "deviceColorId", "screenshotUrl", "screenshotFile", "extraScreenshots", "x", "y",
                                        "scale", "rotation", "tiltX", "tiltY", "shadow", "frameStyle", "bodyDepth", "borderRadius", "glow", "model3d"]
    init(_ d: [String: JSONValue]) {
        let s = d.obj("shadow"), g = d.obj("glow")
        self.init(
            id: d.string("id", UUID().uuidString), deviceId: d.string("deviceId", "iphone-16-pro"),
            deviceColorId: d.string("deviceColorId", "natural-titanium"), screenshotUrl: d.optString("screenshotUrl"),
            extraScreenshots: (d["extraScreenshots"]?.array ?? []).compactMap { $0.object?.optString("url") }.filter { !$0.isEmpty }.map { .init(url: $0) },
            x: d.double("x", 50), y: d.double("y", 50), scale: d.double("scale", 1), rotation: d.double("rotation", 0),
            tiltX: d.double("tiltX", 0), tiltY: d.double("tiltY", 0),
            shadow: .init(enabled: s.bool("enabled", true), color: s.string("color", "rgba(0, 0, 0, 0.4)"), opacity: s["opacity"]?.double?.kept(in: 0...1),
                          blur: s.double("blur", 60), spread: s.double("spread", 0), offsetX: s.double("offsetX", 0), offsetY: s.double("offsetY", 24)),
            frameStyle: d.string("frameStyle", "default"), bodyDepth: d["bodyDepth"]?.double?.kept(in: 0...60), borderRadius: d.double("borderRadius", 16),
            glow: .init(enabled: g.bool("enabled", false), color: g.string("color", "rgba(255,255,255,0.6)"), blur: g.double("blur", 20), spread: g.double("spread", 2)),
            model3d: d["model3d"]?.object.map(MonkrProject.Model3D.init),
            extras: d.without(Self.ownKeys))
    }
    var json: [String: JSONValue] {
        var o = extras
        o["id"] = .string(id); o["deviceId"] = .string(deviceId); o["deviceColorId"] = .string(deviceColorId)
        o["screenshotUrl"] = screenshotUrl.map { .string($0) } ?? .null
        o["screenshotFile"] = .null
        o["extraScreenshots"] = .array(extraScreenshots.map { .object(["url": .string($0.url), "file": .null]) })
        o["x"] = .number(x); o["y"] = .number(y); o["scale"] = .number(scale); o["rotation"] = .number(rotation)
        o["tiltX"] = .number(tiltX); o["tiltY"] = .number(tiltY)
        var s: [String: JSONValue] = ["enabled": .bool(shadow.enabled), "color": .string(shadow.color), "blur": .number(shadow.blur),
                                      "spread": .number(shadow.spread), "offsetX": .number(shadow.offsetX), "offsetY": .number(shadow.offsetY)]
        if let op = shadow.opacity { s["opacity"] = .number(op) }
        o["shadow"] = .object(s)
        o["frameStyle"] = .string(frameStyle)
        if let bodyDepth { o["bodyDepth"] = .number(bodyDepth) }
        o["borderRadius"] = .number(borderRadius)
        if let model3d { o["model3d"] = .object(model3d.json) }
        o["glow"] = .object(["enabled": .bool(glow.enabled), "color": .string(glow.color), "blur": .number(glow.blur), "spread": .number(glow.spread)])
        return o
    }
}

extension MonkrProject.Model3D {
    init(_ d: [String: JSONValue]) {
        self.init(enabled: d.bool("enabled", true), body: PhoneBody(rawValue: d.string("body", "")) ?? .device,
                  reflections: min(1, max(0, d.double("reflections", 0.35))), extras: d.without(["enabled", "body", "reflections"]))
    }
    var json: [String: JSONValue] {
        var o = extras
        o["enabled"] = .bool(enabled); o["body"] = .string(body.rawValue); o["reflections"] = .number(reflections)
        return o
    }
}
