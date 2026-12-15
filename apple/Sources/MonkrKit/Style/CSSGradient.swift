import Foundation

/// The CSS backgrounds Monkr stores in `background.gradientCss`: a comma-separated stack of
/// `linear-gradient()` and `radial-gradient()` layers over an optional final solid colour.
public struct GradientStop: Equatable, Sendable {
    public var color: RGBA
    /// 0...1 along the gradient line, always resolved (missing positions are spread evenly).
    public var position: Double
}

public enum CSSBackgroundLayer: Equatable, Sendable {
    case linear(angleDegrees: Double, stops: [GradientStop])
    case radial(RadialGradient)
    case solid(RGBA)
}

public struct RadialGradient: Equatable, Sendable {
    public enum Shape: Sendable { case circle, ellipse }
    public enum Size: Sendable { case closestSide, farthestSide, closestCorner, farthestCorner }
    public var shape: Shape, size: Size
    /// Centre as fractions of the box (0.5, 0.5 = middle).
    public var cx: Double, cy: Double
    public var stops: [GradientStop]

    /// Radii in box pixels (CSS rules for the four sizing keywords).
    public func radii(width w: Double, height h: Double) -> (rx: Double, ry: Double) {
        let x = cx * w, y = cy * h
        let near = (dx: min(x, w - x), dy: min(y, h - y)), far = (dx: max(x, w - x), dy: max(y, h - y))
        switch (shape, size) {
        case (.circle, .closestSide): let r = min(near.dx, near.dy); return (r, r)
        case (.circle, .farthestSide): let r = max(far.dx, far.dy); return (r, r)
        case (.circle, .closestCorner): let r = hypot(near.dx, near.dy); return (r, r)
        case (.circle, .farthestCorner): let r = hypot(far.dx, far.dy); return (r, r)
        case (.ellipse, .closestSide): return (near.dx, near.dy)
        case (.ellipse, .farthestSide): return (far.dx, far.dy)
        case (.ellipse, .closestCorner): return (near.dx * 2.0.squareRoot(), near.dy * 2.0.squareRoot())
        case (.ellipse, .farthestCorner): return (far.dx * 2.0.squareRoot(), far.dy * 2.0.squareRoot())
        }
    }
}

public enum CSSGradient {
    /// Layers in paint order, topmost first, as CSS lists them.
    public static func parse(_ css: String) -> [CSSBackgroundLayer] {
        splitTopLevel(css).compactMap { layer in
            let t = layer.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("linear-gradient("), let body = argument(t) { return linear(body) }
            if t.hasPrefix("radial-gradient("), let body = argument(t) { return radial(body) }
            return CSSColor.parse(t).map { .solid($0) }
        }
    }

    static func argument(_ s: String) -> String? {
        guard let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")"), open < close else { return nil }
        return String(s[s.index(after: open)..<close])
    }

    /// Splits on commas that are not inside parentheses.
    static func splitTopLevel(_ s: String) -> [String] {
        var out: [String] = [], depth = 0, cur = ""
        for ch in s {
            if ch == "(" { depth += 1 } else if ch == ")" { depth -= 1 }
            if ch == "," && depth == 0 { out.append(cur); cur = "" } else { cur.append(ch) }
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur) }
        return out
    }

    static func linear(_ body: String) -> CSSBackgroundLayer? {
        var parts = splitTopLevel(body)
        var angle = 180.0
        if let first = parts.first?.trimmingCharacters(in: .whitespaces) {
            if first.hasSuffix("deg"), let a = Double(first.dropLast(3)) { angle = a; parts.removeFirst() }
            else if first.hasPrefix("to ") { angle = toAngle(String(first.dropFirst(3))) ?? 180; parts.removeFirst() }
        }
        guard let stops = resolveStops(parts), stops.count >= 2 else { return nil }
        return .linear(angleDegrees: angle, stops: stops)
    }

    static func toAngle(_ dir: String) -> Double? {
        switch Set(dir.split(separator: " ").map(String.init)) {
        case ["top"]: 0
        case ["right"]: 90
        case ["bottom"]: 180
        case ["left"]: 270
        case ["top", "right"]: 45
        case ["bottom", "right"]: 135
        case ["bottom", "left"]: 225
        case ["top", "left"]: 315
        default: nil
        }
    }

    static func radial(_ body: String) -> CSSBackgroundLayer? {
        var parts = splitTopLevel(body)
        var shape = RadialGradient.Shape.ellipse, size = RadialGradient.Size.farthestCorner, cx = 0.5, cy = 0.5
        if let first = parts.first?.trimmingCharacters(in: .whitespaces), !startsWithColor(first) {
            parts.removeFirst()
            var tokens = first.split(separator: " ").map(String.init)
            if let at = tokens.firstIndex(of: "at") {
                let pos = Array(tokens[(at + 1)...]); tokens = Array(tokens[..<at])
                (cx, cy) = position(pos)
            }
            for t in tokens {
                switch t {
                case "circle": shape = .circle
                case "ellipse": shape = .ellipse
                case "closest-side": size = .closestSide
                case "farthest-side": size = .farthestSide
                case "closest-corner": size = .closestCorner
                case "farthest-corner": size = .farthestCorner
                default: return nil     // explicit lengths are not used by Monkr
                }
            }
        }
        guard let stops = resolveStops(parts), stops.count >= 2 else { return nil }
        return .radial(.init(shape: shape, size: size, cx: cx, cy: cy, stops: stops))
    }

    static func startsWithColor(_ s: String) -> Bool {
        s.hasPrefix("#") || s.hasPrefix("rgb") || s.hasPrefix("transparent")
    }

    static func position(_ t: [String]) -> (Double, Double) {
        func frac(_ s: String) -> Double? {
            switch s { case "left", "top": 0; case "center": 0.5; case "right", "bottom": 1
            default: s.hasSuffix("%") ? Double(s.dropLast()).map { $0 / 100 } : nil }
        }
        if t.count == 1 { return (frac(t[0]) ?? 0.5, 0.5) }
        if t.count >= 2 {
            // "top left" style keyword pairs may come in either order.
            if ["top", "bottom"].contains(t[0]) && ["left", "right"].contains(t[1]) { return (frac(t[1]) ?? 0.5, frac(t[0]) ?? 0.5) }
            return (frac(t[0]) ?? 0.5, frac(t[1]) ?? 0.5)
        }
        return (0.5, 0.5)
    }

    /// "color [pct]" entries to resolved stops. `transparent` borrows its neighbour's colour at alpha 0, the
    /// premultiplied look CSS gives (a fade to transparent does not pass through grey).
    static func resolveStops(_ entries: [String]) -> [GradientStop]? {
        var colors: [RGBA] = [], pos: [Double?] = []
        for e in entries {
            let t = e.trimmingCharacters(in: .whitespaces)
            var colorText = t, p: Double? = nil
            if let sp = t.lastIndex(of: " "), t.hasSuffix("%"), let v = Double(t[t.index(after: sp)...].dropLast()) {
                p = v / 100; colorText = String(t[..<sp])
            }
            guard let c = CSSColor.parse(colorText) else { return nil }
            colors.append(c); pos.append(p)
        }
        guard !colors.isEmpty else { return nil }
        for i in colors.indices where colors[i] == .clear {
            let neighbour = (stride(from: i - 1, through: 0, by: -1).first { colors[$0] != .clear })
                ?? ((i + 1)..<colors.count).first { colors[$0] != .clear }
            if let n = neighbour { colors[i] = colors[n].withAlpha(0) }
        }
        if pos[0] == nil { pos[0] = 0 }
        if pos[pos.count - 1] == nil { pos[pos.count - 1] = 1 }
        var i = 0
        while i < pos.count {
            if pos[i] != nil { i += 1; continue }
            let prev = i - 1
            var next = i; while pos[next] == nil { next += 1 }
            let a = pos[prev]!, b = pos[next]!
            for k in i..<next { pos[k] = a + (b - a) * Double(k - prev) / Double(next - prev) }
            i = next
        }
        var last = -Double.infinity
        let stops = zip(colors, pos).map { c, p -> GradientStop in last = max(last, p!); return GradientStop(color: c, position: last) }
        return stops
    }
}
