import Foundation

/// The 3D phones that ship with the app: made in code by `tools/phones3d` from published sizes and the front frame
/// art, never from a bought or downloaded mesh, and with no logo on them.
public struct PhoneModelLibrary: Sendable {
    public struct Model: Decodable, Equatable, Sendable {
        /// Registry device id this body was sized for.
        public var device: String
        public var body: PhoneBody
        /// Width, height and thickness in mm.
        public var size: [Double]
        public var vertexOffset: Int, vertexCount: Int, indexOffset: Int, indexCount: Int
        /// Middle of the body on the frame art, the art's height, and art units per mm, all as fractions of the art's width.
        public var centerX: Double, centerY: Double, artAspect: Double, perMM: Double
        public var screenAspect: Double
    }

    public struct Finish: Decodable, Equatable, Sendable {
        public var metal: String, back: String, ring: String, band: String
        /// How polished the band is, 0 (satin) to 1.
        public var gloss: Double
    }

    struct Index: Decodable {
        var version: Int, unit: Double
        var models: [Model]
        var finishes: [String: [String: Finish]]
    }

    /// Size of one packed vertex: int16 x3 position, uint8 material, uint8 shade, int8 x3 normal, a spare byte, uint16 x2 uv.
    static let vertexStride = 16

    let index: Index
    let bytes: Data

    public init(index json: Data, bytes: Data) throws {
        index = try JSONDecoder().decode(Index.self, from: json)
        self.bytes = bytes
        for m in index.models where m.vertexOffset + m.vertexCount * Self.vertexStride > bytes.count || m.indexOffset + m.indexCount * 2 > bytes.count {
            throw RenderError.missingModel(m.device)
        }
    }

    public static let bundled: PhoneModelLibrary = {
        let json = Bundle.module.url(forResource: "phones3d", withExtension: "json")!
        let bin = Bundle.module.url(forResource: "phones3d", withExtension: "bin")!
        return try! PhoneModelLibrary(index: Data(contentsOf: json), bytes: Data(contentsOf: bin, options: .mappedIfSafe))
    }()

    public var models: [Model] { index.models }

    /// The bodies a device can be shown with. Empty when it has no 3D model at all.
    public func bodies(for deviceID: String) -> [PhoneBody] { index.models.filter { $0.device == deviceID }.map(\.body) }

    /// The asked-for body, or the neutral one when that phone has no detailed model.
    public func model(for deviceID: String, body: PhoneBody) -> Model? {
        index.models.first { $0.device == deviceID && $0.body == body } ?? index.models.first { $0.device == deviceID && $0.body == .neutral }
    }

    public func finish(for device: DeviceMeta, colorID: String) -> Finish {
        if let slug = device.color(id: colorID)?.slug, let f = index.finishes[device.id]?[slug] { return f }
        let band = device.bodyColor(colorID: colorID)
        return Finish(metal: band, back: band, ring: band, band: band, gloss: 0)
    }
}

/// Which body a 3D phone wears.
public enum PhoneBody: String, Codable, CaseIterable, Sendable {
    /// Built to that phone's own size, buttons and cameras.
    case device
    /// The same proportions with nothing that points to a maker: no buttons, cameras, cut-out or ports.
    case neutral
}

extension MonkrProject.SceneObject {
    /// True when this object is drawn as a 3D phone.
    public func isPhone3D(in library: PhoneModelLibrary = .bundled) -> Bool {
        model3d?.enabled == true && frameStyle == "default" && !library.bodies(for: deviceId).isEmpty
    }
}
