import Foundation

/// Canvas sizes, gradients and layout templates, generated from the web presets by `tools/export-devices.mjs`.
public struct Presets: Decodable, Sendable {
    public struct Canvas: Decodable, Equatable, Sendable, Identifiable {
        public var name: String, width: Double, height: Double, category: String?
        public var id: String { name }
    }
    public struct Gradient: Decodable, Equatable, Sendable, Identifiable {
        public var name: String, css: String, category: String?
        public var id: String { name }
    }
    public struct Template: Decodable, Equatable, Sendable, Identifiable {
        public struct Position: Decodable, Equatable, Sendable { public var x, y, scale, rotation, tiltX, tiltY: Double }
        public var id: String, name: String, description: String
        public var positions: [Position]
    }
    public var canvas: [Canvas], gradients: [Gradient], templates: [Template]

    public static let bundled: Presets = {
        let url = Bundle.module.url(forResource: "presets", withExtension: "json")!
        return try! JSONDecoder().decode(Presets.self, from: Data(contentsOf: url))
    }()
}

extension MonkrProject {
    /// Applies a layout template: the first `positions.count` objects take its poses; extra positions clone the
    /// last object (the web "apply layout" behaviour).
    public mutating func apply(template t: Presets.Template) {
        guard let last = sceneObjects.last else { return }
        while sceneObjects.count < t.positions.count {
            var o = last; o.id = UUID().uuidString; o.screenshotUrl = nil; o.extraScreenshots = []
            sceneObjects.append(o)
        }
        for (i, pos) in t.positions.enumerated() where i < sceneObjects.count {
            sceneObjects[i].x = pos.x; sceneObjects[i].y = pos.y; sceneObjects[i].scale = pos.scale
            sceneObjects[i].rotation = pos.rotation; sceneObjects[i].tiltX = pos.tiltX; sceneObjects[i].tiltY = pos.tiltY
        }
    }
}
