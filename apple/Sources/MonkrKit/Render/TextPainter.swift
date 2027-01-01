import Foundation
import CoreGraphics
import CoreText
import CoreImage

/// One piece of canvas text: a web `textBlocks` entry or the legacy `textOverlay`.
public struct TextStyle: Equatable, Sendable {
    public enum Position: String, Sendable { case above, below, custom }
    public var text: String
    public var fontSize = 48.0, fontWeight = 600.0, letterSpacing = -0.5, lineHeight = 1.2
    public var color = "#ffffff", fontFamily = "Inter", textAlign = "center"
    public var position = Position.above
    public var x = 50.0, y = 50.0, tiltX = 0.0, tiltY = 0.0, rotation = 0.0
    public var shadowEnabled = false, shadowColor = "rgba(0, 0, 0, 0.5)", shadowBlur = 0.0, shadowX = 0.0, shadowY = 0.0
    public var arcDegrees = 0.0, pathType = "arc", maxWidth = 0.0

    public init(text: String) { self.text = text }

    public init?(json v: JSONValue) {
        guard let o = v.object else { return nil }
        let text = o.string("text", "")
        guard !text.isEmpty else { return nil }
        self.init(text: text)
        fontSize = o.double("fontSize", 48); fontWeight = o.double("fontWeight", 600)
        letterSpacing = o.double("letterSpacing", -0.5); lineHeight = o.double("lineHeight", 1.2)
        color = o.string("color", "#ffffff"); fontFamily = o.string("fontFamily", "Inter"); textAlign = o.string("textAlign", "center")
        position = Position(rawValue: o.string("position", "above")) ?? .above
        x = o.double("x", 50); y = o.double("y", 50)
        tiltX = o.double("tiltX", 0); tiltY = o.double("tiltY", 0); rotation = o.double("rotation", 0)
        let sh = o.obj("shadow")
        shadowEnabled = sh.bool("enabled", false); shadowColor = sh.string("color", "rgba(0, 0, 0, 0.5)")
        shadowBlur = sh.double("blur", 0); shadowX = sh.double("offsetX", 0); shadowY = sh.double("offsetY", 0)
        arcDegrees = o.double("arcDegrees", 0); pathType = o.string("pathType", "arc"); maxWidth = o.double("maxWidth", 0)
    }

    /// What the web draws: the blocks, or the single legacy overlay when there are no blocks.
    public static func styles(for p: MonkrProject) -> [TextStyle] {
        let blocks = p.textBlocks.compactMap(TextStyle.init(json:))
        if !p.textBlocks.isEmpty { return blocks }
        if let o = p.textOverlay?.object, o.bool("enabled", false), let t = TextStyle(json: .object(o)) { return [t] }
        return []
    }
}

/// Draws text the way the web editor lays it out, with CoreText, into a transparent layer the size of the canvas.
public enum TextPainter {
    /// CSS font-weight (100...900) to Core Text's -1...1 weight scale.
    static func ctWeight(_ css: Double) -> CGFloat {
        let table: [(Double, CGFloat)] = [(100, -0.8), (200, -0.6), (300, -0.4), (400, 0), (500, 0.23), (600, 0.3), (700, 0.4), (800, 0.56), (900, 0.62)]
        let w = min(max(css, 100), 900)
        for i in 1..<table.count where w <= table[i].0 {
            let (a, b) = (table[i - 1], table[i]); return a.1 + (b.1 - a.1) * CGFloat((w - a.0) / (b.0 - a.0))
        }
        return 0.62
    }

    /// The requested family when installed, otherwise the system font, at the requested weight.
    static func font(_ s: TextStyle, size: CGFloat) -> CTFont {
        let traits: [CFString: Any] = [kCTFontWeightTrait: ctWeight(s.fontWeight)]
        var attrs: [CFString: Any] = [kCTFontTraitsAttribute: traits]
        attrs[kCTFontFamilyNameAttribute] = s.fontFamily
        let wanted = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attrs as CFDictionary), size, nil)
        if (CTFontCopyFamilyName(wanted) as String).caseInsensitiveCompare(s.fontFamily) == .orderedSame { return wanted }
        let system = CTFontCreateUIFontForLanguage(.system, size, nil) ?? wanted
        let desc = CTFontCopyFontDescriptor(system)
        let weighted = CTFontDescriptorCreateCopyWithAttributes(desc, [kCTFontTraitsAttribute: traits] as CFDictionary)
        return CTFontCreateWithFontDescriptor(weighted, size, nil)
    }

    static func attributed(_ s: TextStyle, size: CGFloat) -> NSAttributedString {
        let c = CSSColor.parse(s.color) ?? RGBA(1, 1, 1)
        let color = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [c.r, c.g, c.b, c.a])!
        let align: CTTextAlignment = s.textAlign == "left" ? .left : s.textAlign == "right" ? .right : .center
        var alignment = align
        var lineH = CGFloat(s.lineHeight * s.fontSize)
        let settings = [
            CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: &alignment),
            CTParagraphStyleSetting(spec: .minimumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: &lineH),
            CTParagraphStyleSetting(spec: .maximumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: &lineH),
        ]
        let para = settings.withUnsafeBufferPointer { CTParagraphStyleCreate($0.baseAddress, $0.count) }
        return NSAttributedString(string: s.text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font(s, size: size),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): s.letterSpacing,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): para,
        ])
    }

    /// The path the text follows, from the web's `makeTextPath`, centred on the origin.
    static func textPath(type: String, degrees: Double, width: Double) -> CGPath {
        let hw = width / 2
        let p = CGMutablePath()
        if type == "wave" {
            let amp = degrees * 3
            p.move(to: CGPoint(x: -hw, y: 0))
            p.addCurve(to: CGPoint(x: hw, y: 0), control1: CGPoint(x: -hw * 0.5, y: -amp), control2: CGPoint(x: hw * 0.5, y: amp))
            return p
        }
        let requested = max(50, 2000 / abs(degrees))
        let y = degrees > 0 ? requested * 0.3 : -requested * 0.3, sweep = degrees > 0
        // SVG grows an arc radius that is too small to span the chord, so the arc never gets tighter than a semicircle.
        let r = max(requested, hw)
        // SVG endpoint arc (small arc) from (-hw, y) to (hw, y): the centre lies on the x = 0 axis.
        let dy = (r * r - hw * hw).squareRoot()
        // sweep=1 in y-down SVG space is clockwise on screen: the arc bulges upward when degrees > 0.
        let cy = sweep ? y + dy : y - dy
        let a0 = atan2(y - cy, -hw), a1 = atan2(y - cy, hw)
        p.addArc(center: CGPoint(x: 0, y: cy), radius: r, startAngle: a0, endAngle: a1, clockwise: !sweep)
        return p
    }

    /// Points along a path at even steps (flattened), with their cumulative lengths.
    static func polyline(_ path: CGPath) -> (pts: [CGPoint], len: [Double]) {
        var pts: [CGPoint] = [], cur = CGPoint.zero
        path.applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: cur = p[0]; pts.append(cur)
            case .addLineToPoint: cur = p[0]; pts.append(cur)
            case .addQuadCurveToPoint:
                for i in 1...32 { let t = CGFloat(i) / 32, u = 1 - t
                    pts.append(CGPoint(x: u*u*cur.x + 2*u*t*p[0].x + t*t*p[1].x, y: u*u*cur.y + 2*u*t*p[0].y + t*t*p[1].y)) }
                cur = p[1]
            case .addCurveToPoint:
                for i in 1...64 { let t = CGFloat(i) / 64, u = 1 - t
                    pts.append(CGPoint(x: u*u*u*cur.x + 3*u*u*t*p[0].x + 3*u*t*t*p[1].x + t*t*t*p[2].x,
                                       y: u*u*u*cur.y + 3*u*u*t*p[0].y + 3*u*t*t*p[1].y + t*t*t*p[2].y)) }
                cur = p[2]
            default: break
            }
        }
        var len = [0.0]
        for i in 1..<max(pts.count, 1) { len.append(len[i - 1] + Double(hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y))) }
        return (pts, len)
    }

    static func point(at d: Double, on line: (pts: [CGPoint], len: [Double])) -> (CGPoint, Double)? {
        guard line.pts.count > 1, let total = line.len.last, total > 0 else { return nil }
        let t = min(max(d, 0), total)
        var i = 1
        while i < line.len.count - 1 && line.len[i] < t { i += 1 }
        let seg = line.len[i] - line.len[i - 1]
        let f = seg > 0 ? (t - line.len[i - 1]) / seg : 0
        let a = line.pts[i - 1], b = line.pts[i]
        return (CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f), atan2(Double(b.y - a.y), Double(b.x - a.x)))
    }

    /// Renders one text element into a transparent image the size of the canvas (output pixels = canvas px x `scale`).
    public static func layer(_ s: TextStyle, canvasWidth W: Double, canvasHeight H: Double, padding: Double, scale: Double) -> CIImage? {
        let pxW = Int((W * scale).rounded()), pxH = Int((H * scale).rounded())
        guard pxW > 0, pxH > 0, s.fontSize > 0 else { return nil }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!

        let straight = s.arcDegrees == 0
        // The element's box in canvas px (top-left origin) and the point it rotates about.
        var box = CGRect.zero
        var lines: [(CTLine, CGPoint, CGFloat)] = []   // line, origin within box, width
        var pathGeom: (center: CGPoint, scale: Double, size: CGSize)?

        if straight {
            let attr = attributed(s, size: CGFloat(s.fontSize))
            let framesetter = CTFramesetterCreateWithAttributedString(attr)
            let wrapWidth: Double
            switch s.position {
            case .custom: wrapWidth = s.maxWidth > 0 ? W * s.maxWidth / 100 : 1e6
            default: wrapWidth = max((s.maxWidth > 0 ? W * s.maxWidth / 100 : W) - padding * 2, 1)
            }
            let suggested = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(), nil, CGSize(width: wrapWidth, height: 1e6), nil)
            let w = s.position == .custom ? min(ceil(suggested.width), wrapWidth) : wrapWidth
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: CGRect(x: 0, y: 0, width: w, height: 1e6), transform: nil), nil)
            let ctLines = CTFrameGetLines(frame) as! [CTLine]
            var origins = [CGPoint](repeating: .zero, count: ctLines.count)
            CTFrameGetLineOrigins(frame, CFRange(), &origins)
            let lineH = CGFloat(s.lineHeight * s.fontSize)
            let h = lineH * CGFloat(max(ctLines.count, 1))
            for (i, l) in ctLines.enumerated() {
                // CoreText origins are y-up inside the 1e6 frame; rebuild y-down baselines from line heights.
                var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
                let lw = CGFloat(CTLineGetTypographicBounds(l, &asc, &desc, &lead))
                let baseline = lineH * CGFloat(i) + (lineH - (asc + desc)) / 2 + asc
                let trailing = CGFloat(CTLineGetTrailingWhitespaceWidth(l))
                let ink = lw - trailing
                let x: CGFloat = s.textAlign == "left" ? 0 : s.textAlign == "right" ? w - ink : (w - ink) / 2
                lines.append((l, CGPoint(x: x, y: baseline), ink))
            }
            let outer = s.maxWidth > 0 ? W * s.maxWidth / 100 : W
            let blockX = (W - outer) / 2 + padding
            switch s.position {
            case .above: box = CGRect(x: blockX, y: padding * 0.4, width: w, height: h)
            case .below: box = CGRect(x: blockX, y: H - padding * 0.4 - h, width: w, height: h)
            case .custom: box = CGRect(x: W * s.x / 100 - w / 2, y: H * s.y / 100 - h / 2, width: w, height: h)
            }
        } else {
            // Text on a path (arc or wave): the web draws it in an SVG centred on the element.
            let n = Double(s.text.count)
            let svgW = s.position == .custom ? max(400, s.fontSize * n * 0.7) : max(500, s.fontSize * n * 0.7)
            let svgH = s.position == .custom ? max(250, s.fontSize * 4) : max(300, s.fontSize * 4)
            var k = 1.0
            if s.position != .custom { k = min(1, max(W - padding * 2, 1) / svgW) }
            let cx = s.position == .custom ? W * s.x / 100 : W / 2
            let cy: Double
            switch s.position {
            case .above: cy = padding * 0.4 + svgH * k / 2
            case .below: cy = H - padding * 0.4 - svgH * k / 2
            case .custom: cy = H * s.y / 100
            }
            box = CGRect(x: cx - svgW * k / 2, y: cy - svgH * k / 2, width: svgW * k, height: svgH * k)
            pathGeom = (CGPoint(x: cx, y: cy), k, CGSize(width: svgW, height: svgH))
            let attr = attributed(s, size: CGFloat(s.fontSize))
            lines = [(CTLineCreateWithAttributedString(attr), .zero, 0)]
        }

        // Draw the element into its own layer so shadow, rotation and tilt apply to the whole thing.
        let margin = ceil(max(s.fontSize * 0.5, s.shadowEnabled ? abs(s.shadowX) + abs(s.shadowY) + s.shadowBlur * 2 : 0))
        var covered = box
        if let g = pathGeom {   // the web's SVG is overflow: visible, so the layer must cover the whole path, not just its box
            let pts = polyline(textPath(type: s.pathType, degrees: s.arcDegrees, width: g.size.width * 0.85)).pts
            if let minX = pts.map(\.x).min(), let maxX = pts.map(\.x).max(), let minY = pts.map(\.y).min(), let maxY = pts.map(\.y).max() {
                covered = covered.union(CGRect(x: g.center.x + minX * g.scale, y: g.center.y + minY * g.scale,
                                               width: (maxX - minX) * g.scale, height: (maxY - minY) * g.scale))
            }
        }
        let layerRect = covered.insetBy(dx: -margin, dy: -margin)
        let layerW = (layerRect.width * scale).rounded(.up), layerH = (layerRect.height * scale).rounded(.up)
        guard layerW > 0, layerH > 0, layerW < 16_000, layerH < 16_000 else { return nil }
        let lw = Int(layerW), lh = Int(layerH)
        guard let lctx = CGContext(data: nil, width: lw, height: lh, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        lctx.translateBy(x: 0, y: CGFloat(lh)); lctx.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        lctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        if s.shadowEnabled, let sc = CSSColor.parse(s.shadowColor) {
            lctx.setShadow(offset: CGSize(width: s.shadowX * scale, height: -s.shadowY * scale), blur: s.shadowBlur * scale,
                           color: CGColor(colorSpace: cs, components: [sc.r, sc.g, sc.b, sc.a])!)
        }
        if let g = pathGeom {
            let line = polyline(textPath(type: s.pathType, degrees: s.arcDegrees, width: g.size.width * 0.85))
            let ctLine = lines[0].0
            let total = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
            var dist = (line.len.last ?? 0) / 2 - total / 2
            let ox = g.center.x - layerRect.minX, oy = g.center.y - layerRect.minY   // path origin in layer space
            for run in (CTLineGetGlyphRuns(ctLine) as! [CTRun]) {
                let n = CTRunGetGlyphCount(run)
                guard n > 0 else { continue }
                var glyphs = [CGGlyph](repeating: 0, count: n), adv = [CGSize](repeating: .zero, count: n)
                CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetAdvances(run, CFRange(), &adv)
                let attrs = CTRunGetAttributes(run) as NSDictionary
                let f = attrs[kCTFontAttributeName] as! CTFont
                if let c = attrs[kCTForegroundColorAttributeName] { lctx.setFillColor(c as! CGColor) }
                let kern = s.letterSpacing
                for i in 0..<n {
                    let mid = dist + Double(adv[i].width) / 2
                    if let (pt, ang) = point(at: mid, on: line) {
                        lctx.saveGState()
                        lctx.translateBy(x: ox + pt.x * g.scale, y: oy + pt.y * g.scale)
                        lctx.scaleBy(x: g.scale, y: g.scale); lctx.rotate(by: CGFloat(ang))
                        var gl = glyphs[i]; var p = CGPoint(x: -adv[i].width / 2, y: 0)
                        CTFontDrawGlyphs(f, &gl, &p, 1, lctx)
                        lctx.restoreGState()
                    }
                    dist += Double(adv[i].width) + (i < n ? 0 : kern) * 0
                }
            }
        } else {
            for (line, origin, _) in lines {
                lctx.textPosition = CGPoint(x: origin.x + margin, y: origin.y + margin)
                CTLineDraw(line, lctx)
            }
        }
        guard let cg = lctx.makeImage() else { return nil }

        // Place the layer on the canvas: rotate and tilt about the element centre, as CSS transform does.
        let centre = CGPoint(x: box.midX, y: box.midY)
        let ls = CGFloat(scale)
        var img = CIImage(cgImage: cg)
        let rect = CGRect(x: (layerRect.minX) * ls, y: CGFloat(pxH) - layerRect.maxY * ls, width: CGFloat(lw), height: CGFloat(lh))
        img = img.transformed(by: CGAffineTransform(translationX: rect.minX, y: rect.minY))
        let cPx = CGPoint(x: centre.x * ls, y: CGFloat(pxH) - centre.y * ls)
        if s.tiltX != 0 || s.tiltY != 0 {
            let q = Camera.quad(width: Double(rect.width), height: Double(rect.height), tiltX: s.tiltX, tiltY: s.tiltY)
            let rr = s.rotation * .pi / 180
            func place(_ p: Point) -> CGPoint {
                let x = p.x * cos(rr) - p.y * sin(rr), y = p.x * sin(rr) + p.y * cos(rr)
                return CGPoint(x: Double(rect.midX) + x, y: Double(rect.midY) - y)
            }
            // quad() is y-down about the centre; flip to Core Image's y-up and apply the CSS rotation.
            let c = q.map { place(Point($0.x, $0.y)) }
            let f = CIFilter(name: "CIPerspectiveTransform")!
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(CIVector(cgPoint: c[0]), forKey: "inputTopLeft"); f.setValue(CIVector(cgPoint: c[1]), forKey: "inputTopRight")
            f.setValue(CIVector(cgPoint: c[2]), forKey: "inputBottomRight"); f.setValue(CIVector(cgPoint: c[3]), forKey: "inputBottomLeft")
            img = f.outputImage ?? img
        } else if s.rotation != 0 {
            let t = CGAffineTransform(translationX: -cPx.x, y: -cPx.y)
                .concatenating(CGAffineTransform(rotationAngle: -s.rotation * .pi / 180))
                .concatenating(CGAffineTransform(translationX: cPx.x, y: cPx.y))
            img = img.transformed(by: t)
        }
        return img
    }
}
