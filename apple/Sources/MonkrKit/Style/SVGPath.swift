import Foundation
import CoreGraphics

/// Reads the single `<path d="…">` (or `<rect>`) in a device's `display.svg` screen mask into a CGPath, in
/// the SVG's own pixel space. The masks use absolute M, L, H, V, C, A and Z only.
public enum SVGMask {
    public struct Shape: @unchecked Sendable {   // CGPath is immutable once built
        public var path: CGPath
        public var width: Double, height: Double
        public var isFullRect: Bool
    }

    public static func parse(_ svg: String) -> Shape? {
        let size = viewSize(svg)
        guard let size else { return nil }
        if let d = attribute("d", inTag: "path", of: svg), let p = path(d) {
            return Shape(path: p, width: size.0, height: size.1, isFullRect: false)
        }
        if svg.contains("<rect") {
            return Shape(path: CGPath(rect: CGRect(x: 0, y: 0, width: size.0, height: size.1), transform: nil), width: size.0, height: size.1, isFullRect: true)
        }
        return nil
    }

    static func attribute(_ name: String, inTag tag: String, of s: String) -> String? {
        guard let t = s.range(of: "<\(tag)") else { return nil }
        let rest = s[t.upperBound...]
        guard let end = rest.firstIndex(of: ">") else { return nil }
        let tagText = rest[..<end]
        guard let a = tagText.range(of: " \(name)=\"") else { return nil }
        let after = tagText[a.upperBound...]
        guard let q = after.firstIndex(of: "\"") else { return nil }
        return String(after[..<q])
    }

    static func viewSize(_ s: String) -> (Double, Double)? {
        if let vb = attribute("viewBox", inTag: "svg", of: s) {
            let n = vb.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
            if n.count == 4 { return (n[2], n[3]) }
        }
        if let w = attribute("width", inTag: "svg", of: s).flatMap(Double.init), let h = attribute("height", inTag: "svg", of: s).flatMap(Double.init) { return (w, h) }
        return nil
    }

    public static func path(_ d: String) -> CGPath? {
        var tokens: [String] = [], num = ""
        func flush() { if !num.isEmpty { tokens.append(num); num = "" } }
        for ch in d {
            if ch.isLetter && ch != "e" && ch != "E" { flush(); tokens.append(String(ch)) }
            else if ch == "," || ch == " " || ch == "\n" || ch == "\t" { flush() }
            else if ch == "-" && !num.isEmpty && !(num.last == "e" || num.last == "E") { flush(); num = "-" }
            else { num.append(ch) }
        }
        flush()
        let p = CGMutablePath()
        var i = 0, cur = CGPoint.zero, start = CGPoint.zero, cmd = ""
        func next() -> Double? { guard i < tokens.count, let v = Double(tokens[i]) else { return nil }; i += 1; return v }
        while i < tokens.count {
            if tokens[i].first!.isLetter { cmd = tokens[i]; i += 1 }
            switch cmd {
            case "M": guard let x = next(), let y = next() else { return nil }; cur = CGPoint(x: x, y: y); start = cur; p.move(to: cur); cmd = "L"
            case "L": guard let x = next(), let y = next() else { return nil }; cur = CGPoint(x: x, y: y); p.addLine(to: cur)
            case "H": guard let x = next() else { return nil }; cur.x = x; p.addLine(to: cur)
            case "V": guard let y = next() else { return nil }; cur.y = y; p.addLine(to: cur)
            case "C":
                guard let a = next(), let b = next(), let c = next(), let e = next(), let x = next(), let y = next() else { return nil }
                p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: e)); cur = CGPoint(x: x, y: y)
            case "A":
                guard let rx = next(), let ry = next(), let rot = next(), let large = next(), let sweep = next(), let x = next(), let y = next() else { return nil }
                addArc(p, from: cur, rx: rx, ry: ry, rotation: rot, large: large != 0, sweep: sweep != 0, to: CGPoint(x: x, y: y))
                cur = CGPoint(x: x, y: y)
            case "Z", "z": p.closeSubpath(); cur = start
            default: return nil
            }
        }
        return p
    }

    /// SVG endpoint arc to cubic Béziers (W3C implementation notes, F.6.5).
    static func addArc(_ p: CGMutablePath, from a: CGPoint, rx rx0: Double, ry ry0: Double, rotation: Double, large: Bool, sweep: Bool, to b: CGPoint) {
        var rx = abs(rx0), ry = abs(ry0)
        if rx == 0 || ry == 0 || a == b { p.addLine(to: b); return }
        let phi = rotation * .pi / 180, cp = cos(phi), sp = sin(phi)
        let dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2
        let x1 = cp * dx + sp * dy, y1 = -sp * dx + cp * dy
        let lam = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lam > 1 { rx *= lam.squareRoot(); ry *= lam.squareRoot() }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var co = (max(0, num / den)).squareRoot()
        if large == sweep { co = -co }
        let cxp = co * rx * y1 / ry, cyp = -co * ry * x1 / rx
        let cx = cp * cxp - sp * cyp + (a.x + b.x) / 2, cy = sp * cxp + cp * cyp + (a.y + b.y) / 2
        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let s = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0
            return s * acos(max(-1, min(1, (ux * vx + uy * vy) / (hypot(ux, uy) * hypot(vx, vy)))))
        }
        let th1 = angle(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry)
        var dth = angle((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry)
        if !sweep && dth > 0 { dth -= 2 * .pi } else if sweep && dth < 0 { dth += 2 * .pi }
        let segs = Int(ceil(abs(dth) / (.pi / 2)))
        let delta = dth / Double(segs), t = 4.0 / 3.0 * tan(delta / 4)
        var th = th1
        for _ in 0..<segs {
            let c1 = cos(th), s1 = sin(th), c2 = cos(th + delta), s2 = sin(th + delta)
            func map(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: cp * rx * x - sp * ry * y + cx, y: sp * rx * x + cp * ry * y + cy) }
            // map takes unit-ellipse coords scaled by radii inside, so pass unit values.
            p.addCurve(to: map(c2, s2), control1: map(c1 - t * s1, s1 + t * c1), control2: map(c2 + t * s2, s2 - t * c2))
            th += delta
        }
    }
}
