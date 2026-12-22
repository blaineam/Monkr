import Foundation
import CoreGraphics
import CoreImage
import Metal
import simd

/// Draws one 3D phone with Metal and hands it back as a Core Image layer, posed exactly like the flat frame: same
/// 1200 px lens, same tilt order, same place on the canvas. Core Image then adds the shadow and glow as it does for
/// every other device. The look lives in `phone-studio.txt`, which the preview tool shares.
final class PhoneRenderer: @unchecked Sendable {
    enum Failure: Error { case noGPU, setup(String) }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let sampler: MTLSamplerState
    private let library: PhoneModelLibrary
    private let bytes: MTLBuffer
    private let blank: MTLTexture
    private let lock = NSLock()
    private var shots: [String: MTLTexture] = [:]

    static let samples = 4
    /// Largest texture side every supported GPU allows.
    static let maxSide = 16384.0
    /// Twice-size drawing (then averaged down) is used up to this many drawn pixels.
    static let fineLimit = 40_000_000.0

    init(library: PhoneModelLibrary = .bundled) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw Failure.noGPU }
        self.device = device; self.queue = queue; self.library = library
        guard let url = Bundle.module.url(forResource: "phone-studio", withExtension: "txt") else { throw Failure.setup("phone-studio.txt is missing") }
        let source = Self.header + (try String(contentsOf: url, encoding: .utf8)) + Self.stages
        let shaders = try device.makeLibrary(source: source, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = shaders.makeFunction(name: "phoneVertex")
        d.fragmentFunction = shaders.makeFunction(name: "phoneFragment")
        d.colorAttachments[0].pixelFormat = .rgba8Unorm
        d.depthAttachmentPixelFormat = .depth32Float
        d.rasterSampleCount = Self.samples
        pipeline = try device.makeRenderPipelineState(descriptor: d)
        let z = MTLDepthStencilDescriptor(); z.depthCompareFunction = .less; z.isDepthWriteEnabled = true
        let s = MTLSamplerDescriptor(); s.minFilter = .linear; s.magFilter = .linear; s.mipFilter = .linear; s.maxAnisotropy = 8
        s.sAddressMode = .clampToEdge; s.tAddressMode = .clampToEdge
        let buffer = library.bytes.withUnsafeBytes { raw in raw.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: raw.count, options: .storageModeShared) } }
        guard let depth = device.makeDepthStencilState(descriptor: z), let sampler = device.makeSamplerState(descriptor: s), let buffer else { throw Failure.setup("Metal state") }
        depthState = depth; self.sampler = sampler; bytes = buffer
        guard let blank = Self.texture(device, width: 1, height: 1, mipmapped: false) else { throw Failure.setup("texture") }
        var black: [UInt8] = [0, 0, 0, 255]
        blank.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &black, bytesPerRow: 4)
        self.blank = blank
    }

    struct Pose {
        var layout: DeviceLayout
        var tiltX: Double, tiltY: Double
        /// Output pixels per canvas pixel.
        var scale: Double
    }

    /// Must match `PhoneUniforms` in `stages`.
    struct Uniforms {
        var turn: simd_float3x3
        var metal: SIMD4<Float>, back: SIMD4<Float>, ring: SIMD4<Float>, band: SIMD4<Float>, place: SIMD4<Float>
        var offset: SIMD2<Float>, center: SIMD2<Float>, canvas: SIMD2<Float>, cover: SIMD2<Float>
        var unit: Float, perMM: Float, lens: Float, front: Float, gloss: Float, reflect: Float
    }

    /// `y` then `x`, as the CSS transform and `Camera.project` do.
    static func turn(tiltX: Double, tiltY: Double) -> simd_double3x3 {
        let a = tiltX * .pi / 180, b = tiltY * .pi / 180
        let ry = simd_double3x3(rows: [SIMD3(cos(b), 0, sin(b)), SIMD3(0, 1, 0), SIMD3(-sin(b), 0, cos(b))])
        let rx = simd_double3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cos(a), -sin(a)), SIMD3(0, sin(a), cos(a))])
        return rx * ry
    }

    /// The box around the posed phone on the output, y down, in output pixels.
    static func bounds(_ m: PhoneModelLibrary.Model, _ pose: Pose) -> CGRect {
        let k = m.perMM * pose.layout.displayWidth, r = turn(tiltX: pose.tiltX, tiltY: pose.tiltY)
        let off = offset(m, pose.layout)
        let half = SIMD3(m.size[0] / 2 + 0.6, m.size[1] / 2 + 0.6, m.size[2] / 2)
        var box = CGRect.null
        for i in 0..<8 {
            // The camera side stands up to 6 mm proud of the back.
            let corner = SIMD3(i & 1 == 0 ? -half.x : half.x, i & 2 == 0 ? -half.y : half.y, i & 4 == 0 ? half.z : -half.z - 6)
            var p = r * (corner * k + SIMD3(off.x, off.y, 0))
            p.z -= half.z * k
            let w = max(0.05, 1 - p.z / Camera.perspective)
            let c = pose.layout.toCanvas(Point(p.x / w, p.y / w))
            box = box.union(CGRect(x: c.x * pose.scale, y: c.y * pose.scale, width: 0, height: 0))
        }
        return box
    }

    static func offset(_ m: PhoneModelLibrary.Model, _ l: DeviceLayout) -> Point {
        Point((m.centerX - 0.5) * l.displayWidth, (m.centerY - m.artAspect / 2) * l.displayWidth)
    }

    /// The phone as a layer in Core Image's y-up space for an output `canvas` in size, or nil when it is out of view.
    /// `margin` keeps that many pixels beyond the canvas edge, for a shadow that falls back into view.
    func layer(_ m: PhoneModelLibrary.Model, finish: PhoneModelLibrary.Finish, pose: Pose, reflections: Double, canvas: CGSize, margin: Double,
               shot: (key: String, image: CIImage)?, context: CIContext) throws -> CIImage? {
        let view = CGRect(origin: .zero, size: canvas).insetBy(dx: -margin, dy: -margin)
        // Two clear pixels all round, so the silhouette has an edge for the blur to work from.
        var area = Self.bounds(m, pose).insetBy(dx: -2, dy: -2).intersection(view).integral
        guard !area.isNull, area.width >= 1, area.height >= 1 else { return nil }
        if area.width > Self.maxSide || area.height > Self.maxSide { area = area.intersection(CGRect(origin: .zero, size: canvas)).integral }
        guard area.width <= Self.maxSide, area.height <= Self.maxSide, area.width >= 1, area.height >= 1 else { throw Failure.setup("picture too large") }
        let fine = area.width * area.height * 4 <= Self.fineLimit && max(area.width, area.height) * 2 <= Self.maxSide ? 2.0 : 1.0
        let W = Int(area.width * fine), H = Int(area.height * fine)

        let l = pose.layout, s = l.scale * pose.scale * fine, r = l.rotationDegrees * .pi / 180
        let k = m.perMM * l.displayWidth, off = Self.offset(m, l)
        let t = Self.turn(tiltX: pose.tiltX, tiltY: pose.tiltY)
        let texture = shot.flatMap { screenshot($0.key, $0.image, context) }
        var cover = SIMD2<Float>(1, 1)
        if let texture {
            let a = Double(texture.width) / Double(texture.height)
            if a > m.screenAspect { cover.x = Float(m.screenAspect / a) } else { cover.y = Float(a / m.screenAspect) }
        }
        func linear(_ css: String) -> SIMD4<Float> {
            let c = CSSColor.parse(css) ?? RGBA(0.23, 0.24, 0.25)
            return SIMD4(Float(pow(c.r, 2.2)), Float(pow(c.g, 2.2)), Float(pow(c.b, 2.2)), 1)
        }
        func f(_ v: Double) -> Float { Float(v) }
        var u = Uniforms(turn: simd_float3x3(columns: (SIMD3<Float>(t.columns.0), SIMD3<Float>(t.columns.1), SIMD3<Float>(t.columns.2))),
                         metal: linear(finish.metal), back: linear(finish.back), ring: linear(finish.ring), band: linear(finish.band),
                         place: SIMD4(f(s * cos(r)), f(s * sin(r)), f(-s * sin(r)), f(s * cos(r))),
                         offset: SIMD2(f(off.x), f(off.y)),
                         center: SIMD2(f((l.center.x * pose.scale - area.minX) * fine), f((l.center.y * pose.scale - area.minY) * fine)),
                         canvas: SIMD2(Float(W), Float(H)), cover: cover,
                         unit: f(library.index.unit), perMM: f(k), lens: f(Camera.perspective), front: f(m.size[2] / 2 * k),
                         gloss: f(finish.gloss), reflect: f(min(1, max(0, reflections))))

        guard let out = Self.texture(device, width: W, height: H, mipmapped: false, usage: [.renderTarget, .shaderRead], storage: .private),
              let color = multisample(.rgba8Unorm, W, H), let depth = multisample(.depth32Float, W, H),
              let commands = queue.makeCommandBuffer() else { throw Failure.setup("not enough graphics memory") }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color; pass.colorAttachments[0].resolveTexture = out
        pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = depth; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .dontCare; pass.depthAttachment.clearDepth = 1
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { throw Failure.setup("encoder") }
        e.setRenderPipelineState(pipeline); e.setDepthStencilState(depthState); e.setCullMode(.none)
        e.setVertexBuffer(bytes, offset: m.vertexOffset, index: 0)
        e.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        e.setFragmentTexture(texture ?? blank, index: 0); e.setFragmentSamplerState(sampler, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: m.indexCount, indexType: .uint16, indexBuffer: bytes, indexBufferOffset: m.indexOffset)
        e.endEncoding()
        commands.commit(); commands.waitUntilCompleted()
        if let error = commands.error { throw Failure.setup(error.localizedDescription) }

        // The shader writes the picture bottom row first, which is how Core Image reads a texture.
        guard var image = CIImage(mtlTexture: out, options: [.colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!]) else { throw Failure.setup("layer") }
        if fine != 1 { image = image.transformed(by: CGAffineTransform(scaleX: 1 / fine, y: 1 / fine)) }
        return image.transformed(by: CGAffineTransform(translationX: area.minX, y: canvas.height - area.maxY))
    }

    // MARK: Textures

    private static func texture(_ device: MTLDevice, width: Int, height: Int, mipmapped: Bool, usage: MTLTextureUsage = .shaderRead, storage: MTLStorageMode = .shared) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: mipmapped)
        d.usage = usage; d.storageMode = storage
        return device.makeTexture(descriptor: d)
    }

    /// Multisample targets live only in tile memory where the GPU has it, so a large export costs no extra RAM.
    private func multisample(_ format: MTLPixelFormat, _ w: Int, _ h: Int) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
        d.textureType = .type2DMultisample; d.sampleCount = Self.samples; d.usage = .renderTarget
        d.storageMode = device.supportsFamily(.apple2) ? .memoryless : .private
        if let t = device.makeTexture(descriptor: d) { return t }
        d.storageMode = .private
        return device.makeTexture(descriptor: d)
    }

    /// The screenshot with smaller copies, so small text stays clean when the phone is far away or turned.
    private func screenshot(_ key: String, _ image: CIImage, _ context: CIContext) -> MTLTexture? {
        lock.lock(); if let t = shots[key] { lock.unlock(); return t }; lock.unlock()
        let e = image.extent, k = min(1, 8192 / max(e.width, e.height))
        let w = max(1, Int(e.width * k)), h = max(1, Int(e.height * k))
        guard let cg = context.createCGImage(image, from: e, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!),
              let t = Self.texture(device, width: w, height: h, mipmapped: true) else { return nil }
        let bitmap = BackgroundPainter.bitmap(width: w, height: h)
        bitmap.interpolationQuality = .high
        bitmap.setFillColor(CGColor(gray: 0, alpha: 1)); bitmap.fill(CGRect(x: 0, y: 0, width: w, height: h))
        bitmap.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = bitmap.data else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: bitmap.bytesPerRow)
        if t.mipmapLevelCount > 1, let c = queue.makeCommandBuffer(), let b = c.makeBlitCommandEncoder() {
            b.generateMipmaps(for: t); b.endEncoding(); c.commit(); c.waitUntilCompleted()
        }
        lock.lock(); if shots.count > 24 { shots.removeAll() }; shots[key] = t; lock.unlock()
        return t
    }

    // MARK: Metal around the shared look

    static let header = """
    #include <metal_stdlib>
    using namespace metal;
    typedef float2 vec2; typedef float3 vec3; typedef float4 vec4;

    """

    static let stages = """

    struct PhoneVertex { packed_short3 pos; uchar material; uchar shade; packed_char3 normal; char spare; ushort2 uv; };
    struct PhoneUniforms {
        float3x3 turn;
        float4 metal, back, ring, band, place;
        float2 offset, center, canvas, cover;
        float unit, perMM, lens, front, gloss, reflect;
    };
    struct PhoneOut { float4 position [[position]]; float3 normal; float3 toEye; float2 uv; float shade; float material [[flat]]; };

    vertex PhoneOut phoneVertex(uint id [[vertex_id]], const device PhoneVertex *mesh [[buffer(0)]], constant PhoneUniforms &u [[buffer(1)]]) {
        PhoneVertex v = mesh[id];
        float3 p = u.turn * (float3(short3(v.pos)) * u.unit * u.perMM + float3(u.offset, 0.0));
        p.z -= u.front;
        float w = 1.0 - p.z / u.lens;
        float2 q = float2(u.place.x * p.x + u.place.z * p.y, u.place.y * p.x + u.place.w * p.y) + u.center * w;
        PhoneOut o;
        // y runs down the page and up the texture: see the note where the layer is made.
        o.position = float4(q.x / u.canvas.x * 2.0 - w, q.y / u.canvas.y * 2.0 - w, (1000.0 - p.z) * 0.0008, w);
        float3 n = u.turn * (float3(char3(v.normal)) / 127.0);
        o.normal = float3(n.x, -n.y, n.z);
        o.toEye = float3(-p.x, p.y, u.lens - p.z);
        o.uv = float2(v.uv) / 65535.0;
        o.shade = float(v.shade) / 255.0;
        o.material = float(v.material);
        return o;
    }

    fragment float4 phoneFragment(PhoneOut in [[stage_in]], constant PhoneUniforms &u [[buffer(1)]], texture2d<float> shot [[texture(0)]], sampler s [[sampler(0)]]) {
        StudioLook look;
        look.metal = u.metal.rgb; look.back = u.back.rgb; look.ring = u.ring.rgb; look.band = u.band.rgb;
        look.gloss = u.gloss; look.reflect = u.reflect;
        float3 c = shot.sample(s, (in.uv - 0.5) * u.cover + 0.5).rgb;
        return studioShade(in.material, in.normal, in.toEye, in.uv, in.shade, c, look);
    }
    """
}
