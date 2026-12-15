import Foundation

/// What `monkr render` does: one framed image per screenshot, swapped onto the project's first device.
public struct BatchRender {
    public struct Options: Sendable {
        public var format: StillFormat?, scale: Int?, trim: Bool?
        public init(format: StillFormat? = nil, scale: Int? = nil, trim: Bool? = nil) { self.format = format; self.scale = scale; self.trim = trim }
    }
    public struct Output: Sendable { public var data: Data, format: StillFormat, index: Int }

    public let renderer: MonkrRenderer
    public init(renderer: MonkrRenderer) { self.renderer = renderer }

    /// `screenshots` are data URLs; empty means the project's own (primary, then extras), like the web headless route.
    public func render(_ project: MonkrProject, screenshots: [String], options: Options = .init()) throws -> [Output] {
        guard !project.sceneObjects.isEmpty else { throw BatchError.noSceneObjects }
        var p = project
        let format = options.format ?? StillFormat(rawValue: project.exportConfig.format) ?? .png
        let scale = options.scale ?? project.exportConfig.scale
        if let t = options.trim { p.exportConfig.trimTransparent = t }
        let first = project.sceneObjects[0]
        let shots = screenshots.isEmpty ? ([first.screenshotUrl] + first.extraScreenshots.map { Optional($0.url) }).compactMap { $0 } : screenshots
        let exporter = StillExporter(renderer: renderer)
        let items: [String?] = shots.isEmpty ? [nil] : shots.map { Optional($0) }
        return try items.enumerated().map { i, shot in
            if let shot { p.sceneObjects[0].screenshotUrl = shot }
            return Output(data: try exporter.data(p, format: format, scale: scale), format: format, index: i)
        }
    }

    public enum BatchError: Error, Equatable { case noSceneObjects }

    /// A project for `--device/--color/--canvas` when no `.monkr` exists yet (same defaults as the JS CLI).
    public static func defaultProject(device: String?, color: String?, canvas: String?) -> MonkrProject {
        let wh = (canvas ?? "1320x2868").split(separator: "x").compactMap { Double($0) }
        var o = MonkrProject.SceneObject(id: "obj-1", deviceId: device ?? "iphone-17-pro-max", deviceColorId: color ?? "cosmic-orange")
        o.shadow = .init(enabled: true, color: "rgba(0,0,0,0.4)", blur: 60, offsetY: 0)
        return MonkrProject(background: .init(type: "gradient", solidColor: "#1e1b4b",
                                              gradientCss: "linear-gradient(160deg, #1a0a2e 0%, #16213e 50%, #0a1628 100%)", gradientName: "Cosmic Hero"),
                            canvasSize: .init(width: wh.count == 2 ? wh[0] : 1320, height: wh.count == 2 ? wh[1] : 2868),
                            padding: 60, sceneObjects: [o])
    }
}
