import Foundation
import CoreImage
import CoreGraphics

public enum RenderError: Error, Equatable { case emptyCanvas, unknownDevice(String), missingFrame(String), missingModel(String), badScale(Double) }

/// Renders a `MonkrProject` to a Core Image graph (GPU on Metal) the same way the web editor composes its
/// DOM: background, then each scene object (screenshot masked into the screen, frame art over it, tilt,
/// shadow, glow). The result is an infinite-extent-free `CIImage` of exactly canvas size x scale; callers
/// render it into a pixel buffer (video) or a bitmap (still).
public final class MonkrRenderer: @unchecked Sendable {
    public let registry: DeviceRegistry
    public let art: DeviceArtSource
    public let context: CIContext
    /// Things the renderer could not draw yet (CSS-drawn devices, magic backgrounds): never silent.
    public private(set) var warnings: Set<String> = []

    private let lock = NSLock()
    private var frameCache: [String: CIImage] = [:]
    private var shotCache: [String: CIImage] = [:]
    private var maskCache: [String: CIImage] = [:]
    private var bgCache: (key: String, image: CIImage)?
    /// Built on the first 3D phone; a failure (no GPU) is remembered so the flat frame is used without trying again.
    private lazy var phones = Result { try PhoneRenderer() }

    public init(registry: DeviceRegistry = .bundled, art: DeviceArtSource, context: CIContext? = nil) {
        self.registry = registry; self.art = art
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // sRGB working space: the browser blends and blurs in gamma-encoded sRGB, so match it.
        self.context = context ?? CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
    }

    // MARK: Entry point

    /// `scale` is output pixels per canvas px: 1...4 for export, a fraction (down to 0.05) for previews.
    public func render(_ p: MonkrProject, scale: Double = 1) throws -> CIImage {
        guard (0.05...4).contains(scale) else { throw RenderError.badScale(scale) }
        let W = Int((p.canvasSize.width * scale).rounded()), H = Int((p.canvasSize.height * scale).rounded())
        guard W > 0, H > 0 else { throw RenderError.emptyCanvas }
        let canvas = CGRect(x: 0, y: 0, width: W, height: H)
        var out = try background(p, width: W, height: H)
        // Same stacking as the web canvas: text "above" sits behind the devices; "below" and "custom" text sit on top.
        let texts = TextStyle.styles(for: p)
        func draw(_ s: TextStyle) {
            if let t = TextPainter.layer(s, canvasWidth: p.canvasSize.width, canvasHeight: p.canvasSize.height, padding: p.padding, scale: scale) {
                out = t.composited(over: out)
            }
        }
        for t in texts where t.position == .above { draw(t) }
        for o in p.sceneObjects {
            if let layer = try object(o, in: p, scale: scale, canvasHeight: Double(H)) { out = layer.composited(over: out) }
        }
        for t in texts where t.position != .above { draw(t) }
        return out.cropped(to: canvas)
    }

    func note(_ s: String) { lock.lock(); warnings.insert(s); lock.unlock() }

    /// A bitmap sized for on-screen preview: the whole canvas scaled so its long edge is at most `longEdge` px.
    public func previewImage(_ p: MonkrProject, longEdge: Double) throws -> CGImage {
        let long = max(p.canvasSize.width, p.canvasSize.height)
        let image = try render(p, scale: min(1, max(0.05, longEdge / max(long, 1))))
        guard let cg = context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) else { throw RenderError.emptyCanvas }
        return cg
    }

    // MARK: Background

    func background(_ p: MonkrProject, width: Int, height: Int) throws -> CIImage {
        let b = p.background
        let key = "\(b.type)|\(b.solidColor)|\(b.gradientCss)|\(b.imageUrl?.count ?? 0)|\(width)x\(height)"
        lock.lock(); if let c = bgCache, c.key == key { lock.unlock(); return c.image }; lock.unlock()
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        var image: CIImage
        switch b.type {
        case "transparent":
            image = CIImage(color: .clear).cropped(to: rect)
        case "solid":
            let c = CSSColor.parse(b.solidColor) ?? RGBA(0, 0, 0)
            image = CIImage(color: CIColor(red: c.r, green: c.g, blue: c.b, alpha: c.a)).cropped(to: rect)
        case "image":
            if let s = b.imageUrl, let d = ImageData.dataURLBytes(s), let cg = ImageData.cgImage(from: d) {
                image = Self.cover(CIImage(cgImage: cg), into: rect)
            } else { fallthrough }
        default:
            if b.type == "magic" { note("magic background is not rendered yet (using the gradient)") }
            image = CIImage(cgImage: BackgroundPainter.paint(layers: CSSGradient.parse(b.gradientCss), width: width, height: height))
        }
        lock.lock(); bgCache = (key, image); lock.unlock()
        return image
    }

    /// CSS `object-fit: cover`: scale to fill `rect`, centre, crop.
    static func cover(_ img: CIImage, into rect: CGRect) -> CIImage {
        let e = img.extent
        let s = max(rect.width / e.width, rect.height / e.height)
        let scaled = img.transformed(by: CGAffineTransform(scaleX: s, y: s))
        let dx = rect.midX - scaled.extent.midX, dy = rect.midY - scaled.extent.midY
        return scaled.transformed(by: CGAffineTransform(translationX: dx, y: dy)).cropped(to: rect)
    }

    // MARK: Objects

    func object(_ o: MonkrProject.SceneObject, in p: MonkrProject, scale s: Double, canvasHeight H: Double) throws -> CIImage? {
        guard let device = registry.device(id: o.deviceId) else { throw RenderError.unknownDevice(o.deviceId) }
        let shot = o.screenshotUrl.flatMap(screenshot)
        let layout = DeviceLayout(object: o, device: device, canvas: p.canvasSize, padding: p.padding,
                                  screenshotSize: shot.map { (Double($0.extent.width), Double($0.extent.height)) })
        if o.isPhone3D() {
            do {
                let canvas = CGSize(width: (p.canvasSize.width * s).rounded(), height: H)
                guard let phone = try phone3D(o, device: device, layout: layout, shot: shot, scale: s, canvas: canvas) else { return nil }
                return Self.lit(phone, o, unit: layout.scale * s, rotation: layout.rotationDegrees)
            } catch { note("3D phones need a GPU this machine does not offer (using the flat frame): \(error)") }
        }
        guard var artImage = try deviceArt(o, device: device, layout: layout, shot: shot) else { return nil }

        // Pre-shrink with Lanczos so the perspective warp samples near 1:1 (no aliasing on big art).
        let target = layout.displayWidth * layout.scale * s
        let k = min(1, target / artImage.extent.width)
        if k < 0.98 {
            let f = CIFilter(name: "CILanczosScaleTransform")!
            f.setValue(artImage, forKey: kCIInputImageKey); f.setValue(k, forKey: kCIInputScaleKey); f.setValue(1, forKey: kCIInputAspectRatioKey)
            artImage = f.outputImage!
        }

        // The four canvas corners (CSS y-down) -> Core Image's y-up space.
        let c = layout.corners(tiltX: o.tiltX, tiltY: o.tiltY).map { CGPoint(x: $0.x * s, y: H - $0.y * s) }
        let warp = CIFilter(name: "CIPerspectiveTransform")!
        warp.setValue(artImage, forKey: kCIInputImageKey)
        warp.setValue(CIVector(cgPoint: c[0]), forKey: "inputTopLeft")
        warp.setValue(CIVector(cgPoint: c[1]), forKey: "inputTopRight")
        warp.setValue(CIVector(cgPoint: c[2]), forKey: "inputBottomRight")
        warp.setValue(CIVector(cgPoint: c[3]), forKey: "inputBottomLeft")
        var image = warp.outputImage!

        // Body depth: stack flat slices of the silhouette, in the band's finish, behind the front face (web `bodyDepth`).
        if let depth = o.bodyDepth, depth > 0.5, o.frameStyle == "default", device.supportsBodyDepth {
            let d = min(60, depth)
            let hex = device.bodyColor(colorID: o.deviceColorId)
            let col = CSSColor.parse(hex) ?? RGBA(0.23, 0.24, 0.25)
            let shade = 0.72                                          // the walls sit in shade relative to the lit band
            let tint = artImage.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: col.r * shade, y: col.g * shade, z: col.b * shade, w: 0)])
            let steps = max(2, Int(min(40, d * 1.5)))
            var stack: CIImage?
            for i in stride(from: steps, through: 1, by: -1) {
                let z = -d * Double(i) / Double(steps)
                let q = layout.corners(tiltX: o.tiltX, tiltY: o.tiltY, z: z).map { CGPoint(x: $0.x * s, y: H - $0.y * s) }
                let f = CIFilter(name: "CIPerspectiveTransform")!
                f.setValue(tint, forKey: kCIInputImageKey)
                f.setValue(CIVector(cgPoint: q[0]), forKey: "inputTopLeft"); f.setValue(CIVector(cgPoint: q[1]), forKey: "inputTopRight")
                f.setValue(CIVector(cgPoint: q[2]), forKey: "inputBottomRight"); f.setValue(CIVector(cgPoint: q[3]), forKey: "inputBottomLeft")
                let slice = f.outputImage!
                stack = stack.map { slice.composited(over: $0) } ?? slice
            }
            if let stack { image = image.composited(over: stack) }
        }

        return Self.lit(image, o, unit: layout.scale * s, rotation: layout.rotationDegrees)
    }

    /// The object's own glow and shadow under it. `unit` is output px per css px in the object's space.
    static func lit(_ layer: CIImage, _ o: MonkrProject.SceneObject, unit: Double, rotation: Double) -> CIImage {
        var image = layer
        let rot = rotation * .pi / 180
        if o.glow.enabled, let col = CSSColor.parse(o.glow.color) {
            image = Self.dropShadow(of: image, color: col, dx: 0, dy: 0, sigma: o.glow.blur / 2 * unit, spread: 0)
        }
        if o.shadow.enabled, let col = CSSColor.shadow(color: o.shadow.color, opacity: o.shadow.opacity) {
            // The offset is in the object's own (rotated) space; CSS y is down.
            let dx = (o.shadow.offsetX * cos(rot) - o.shadow.offsetY * sin(rot)) * unit
            let dy = (o.shadow.offsetX * sin(rot) + o.shadow.offsetY * cos(rot)) * unit
            image = Self.dropShadow(of: image, color: col, dx: dx, dy: dy, sigma: o.shadow.blur / 2 * unit, spread: o.shadow.spread * unit)
        }
        return image
    }

    /// The device as a real 3D phone, already in its place on an output `canvas` in size.
    func phone3D(_ o: MonkrProject.SceneObject, device: DeviceMeta, layout: DeviceLayout, shot: CIImage?, scale s: Double, canvas: CGSize) throws -> CIImage? {
        lock.lock(); let made = phones; lock.unlock()
        let renderer = try made.get(), library = PhoneModelLibrary.bundled, look = o.model3d ?? .init()
        guard let model = library.model(for: device.id, body: look.body) else { throw RenderError.missingModel(device.id) }
        // Keep enough of the phone beyond the canvas edge that its shadow or glow still falls back into the picture.
        var reach = 0.0
        if o.shadow.enabled { reach = o.shadow.blur * 1.5 + max(0, o.shadow.spread) + max(abs(o.shadow.offsetX), abs(o.shadow.offsetY)) }
        if o.glow.enabled { reach = max(reach, o.glow.blur * 1.5) }
        return try renderer.layer(model, finish: library.finish(for: device, colorID: o.deviceColorId),
                                  pose: .init(layout: layout, tiltX: o.tiltX, tiltY: o.tiltY, scale: s), reflections: look.reflections,
                                  canvas: canvas, margin: (reach * layout.scale * s).rounded(.up),
                                  shot: shot.flatMap { image in o.screenshotUrl.map { ("\($0.count):\($0.hashValue)", image) } }, context: context)
    }

    /// The device in its own flat space: art pixels, y-up, extent (0,0,w,h).
    func deviceArt(_ o: MonkrProject.SceneObject, device: DeviceMeta, layout: DeviceLayout, shot: CIImage?) throws -> CIImage? {
        if device.isCSSDrawn { note("CSS-drawn devices (TV, browser) render as a plain screen for now") }
        if o.frameStyle == "none" || device.isCSSDrawn {
            // Screenshot only, rounded by borderRadius (css px), at the display box size.
            let w = layout.displayWidth, h = layout.displayHeight
            let rect = CGRect(x: 0, y: 0, width: w, height: h)
            let base = shot.map { Self.cover($0, into: rect) } ?? CIImage(color: .black).cropped(to: rect)
            let mask = roundedMask(width: Int(w.rounded(.up)), height: Int(h.rounded(.up)), radius: o.borderRadius)
            return Self.mask(base, with: mask)
        }
        let key = "\(device.slug)/\(o.deviceColorId)"
        guard let colorSlug = device.color(id: o.deviceColorId)?.slug else { throw RenderError.missingFrame(device.id) }
        let frame = try frameImage(device: device, colorSlug: colorSlug, key: key)
        let aw = frame.extent.width, ah = frame.extent.height
        let k = aw / device.pngW                                          // art px per registry px (1 when art matches the registry)
        let r = device.screenRect
        let toArt = device.pngW / layout.displayWidth * k                 // css display px -> art px (for the 1 px bleed)
        let isWatch = device.category == "watch"
        var sw = r.width / 100 * aw, sh = r.height / 100 * ah
        var sx = r.left / 100 * aw, sy = r.top / 100 * ah                  // y-down
        let bleedX = isWatch ? sw * 0.024 : 1 * toArt, bleedY = isWatch ? sh * 0.024 : 1 * toArt
        sx -= bleedX; sy -= bleedY; sw += bleedX * 2; sh += bleedY * 2
        let screenRect = CGRect(x: sx, y: ah - sy - sh, width: sw, height: sh)   // y-up
        let content = shot.map { Self.cover($0, into: screenRect) } ?? CIImage(color: .black).cropped(to: screenRect)
        let maskImage = try screenMask(device: device, width: Int(sw.rounded()), height: Int(sh.rounded()))
        let masked = Self.mask(content, with: maskImage.transformed(by: CGAffineTransform(translationX: screenRect.minX, y: screenRect.minY)))
        let frameLayer = o.frameStyle == "outline" ? frame.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.3)]) : frame
        return frameLayer.composited(over: masked)
    }

    // MARK: Assets (cached)

    func frameImage(device: DeviceMeta, colorSlug: String, key: String) throws -> CIImage {
        lock.lock(); if let c = frameCache[key] { lock.unlock(); return c }; lock.unlock()
        guard let cg = art.frameImage(device: device, colorSlug: colorSlug) else { throw RenderError.missingFrame("\(device.id)/\(colorSlug)") }
        let img = CIImage(cgImage: cg)
        lock.lock(); frameCache[key] = img; lock.unlock()
        return img
    }

    func screenshot(_ url: String) -> CIImage? {
        let key = "\(url.count):\(url.hashValue)"
        lock.lock(); if let c = shotCache[key] { lock.unlock(); return c }; lock.unlock()
        guard let d = ImageData.dataURLBytes(url), let cg = ImageData.cgImage(from: d) else { return nil }
        let img = CIImage(cgImage: cg)
        lock.lock(); shotCache[key] = img; lock.unlock()
        return img
    }

    /// The screen mask scaled to (width x height) px; alpha is coverage.
    func screenMask(device: DeviceMeta, width: Int, height: Int) throws -> CIImage {
        let key = "\(device.slug)|\(width)x\(height)"
        lock.lock(); if let c = maskCache[key] { lock.unlock(); return c }; lock.unlock()
        let ctx = BackgroundPainter.bitmap(width: width, height: height)
        if let svg = art.maskSVG(device: device), let shape = SVGMask.parse(svg), !shape.isFullRect {
            ctx.scaleBy(x: CGFloat(width) / shape.width, y: CGFloat(height) / shape.height)
            ctx.translateBy(x: 0, y: shape.height); ctx.scaleBy(x: 1, y: -1)        // SVG is y-down
            ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.addPath(shape.path); ctx.fillPath()
        } else {
            ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let img = CIImage(cgImage: ctx.makeImage()!)
        lock.lock(); maskCache[key] = img; lock.unlock()
        return img
    }

    func roundedMask(width: Int, height: Int, radius: Double) -> CIImage {
        let ctx = BackgroundPainter.bitmap(width: max(1, width), height: max(1, height))
        let r = min(radius, Double(min(width, height)) / 2)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height), cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.fillPath()
        return CIImage(cgImage: ctx.makeImage()!)
    }

    // MARK: Compositing helpers

    /// `image` kept only where `mask` has alpha (multiplies alpha by the mask's).
    static func mask(_ image: CIImage, with mask: CIImage) -> CIImage {
        image.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: mask])
    }

    /// CSS `drop-shadow` (and, with a zero offset, a glow): the silhouette tinted, optionally grown by
    /// `spread`, blurred with a Gaussian of `sigma`, moved by (dx, dy) in y-down px, under the image.
    static func dropShadow(of image: CIImage, color: RGBA, dx: Double, dy: Double, sigma: Double, spread: Double) -> CIImage {
        let ext = image.extent
        var tint = image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: color.a),
            "inputBiasVector": CIVector(x: color.r, y: color.g, z: color.b, w: 0)])
        if spread > 0.5 { tint = tint.clampedToExtent().applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: spread]).cropped(to: ext.insetBy(dx: -spread, dy: -spread)) }
        var blurred = tint
        if sigma > 0.01 {
            blurred = tint.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: sigma]).cropped(to: tint.extent.insetBy(dx: -sigma * 3, dy: -sigma * 3))
        }
        let moved = blurred.transformed(by: CGAffineTransform(translationX: dx, y: -dy))
        return image.composited(over: moved)
    }
}
