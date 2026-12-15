import Foundation

public struct RGBA: Equatable, Sendable {
    public var r: Double, g: Double, b: Double, a: Double   // 0...1, non-premultiplied
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    public static let clear = RGBA(0, 0, 0, 0)
    public func withAlpha(_ a: Double) -> RGBA { RGBA(r, g, b, a) }
}

/// The colour forms Monkr's presets and saved projects use: hex (3/4/6/8), rgb()/rgba() with commas or the
/// space-and-slash form, `transparent`, and a few names. Returns nil for anything else.
public enum CSSColor {
    public static func parse(_ input: String) -> RGBA? {
        let s = input.trimmingCharacters(in: .whitespaces).lowercased()
        if s.hasPrefix("#") { return hex(String(s.dropFirst())) }
        if s == "transparent" { return .clear }
        if let n = names[s] { return n }
        if s.hasPrefix("rgb"), let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")"), open < close {
            return rgbFunction(String(s[s.index(after: open)..<close]))
        }
        return nil
    }

    static let names: [String: RGBA] = ["white": RGBA(1, 1, 1), "black": RGBA(0, 0, 0)]

    static func hex(_ h: String) -> RGBA? {
        guard h.allSatisfy(\.isHexDigit) else { return nil }
        let digits = Array(h)
        func byte(_ i: Int, _ len: Int) -> Double? {
            let str = len == 1 ? String([digits[i], digits[i]]) : String(digits[i..<(i + 2)])
            return UInt8(str, radix: 16).map { Double($0) / 255 }
        }
        switch digits.count {
        case 3, 4:
            guard let r = byte(0, 1), let g = byte(1, 1), let b = byte(2, 1) else { return nil }
            return RGBA(r, g, b, digits.count == 4 ? (byte(3, 1) ?? 1) : 1)
        case 6, 8:
            guard let r = byte(0, 2), let g = byte(2, 2), let b = byte(4, 2) else { return nil }
            return RGBA(r, g, b, digits.count == 8 ? (byte(6, 2) ?? 1) : 1)
        default: return nil
        }
    }

    static func rgbFunction(_ body: String) -> RGBA? {
        // "r, g, b[, a]" or "r g b [/ a]"; relative-colour syntax (`from …`) is handled by the caller.
        if body.contains("from") { return nil }
        let parts = body.replacingOccurrences(of: "/", with: " ").replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: { $0 == " " }).map(String.init)
        guard parts.count == 3 || parts.count == 4 else { return nil }
        func channel(_ t: String) -> Double? {
            t.hasSuffix("%") ? Double(t.dropLast()).map { $0 / 100 } : Double(t).map { $0 / 255 }
        }
        func alpha(_ t: String) -> Double? { t.hasSuffix("%") ? Double(t.dropLast()).map { $0 / 100 } : Double(t) }
        guard let r = channel(parts[0]), let g = channel(parts[1]), let b = channel(parts[2]) else { return nil }
        let a = parts.count == 4 ? alpha(parts[3]) : 1
        guard let a else { return nil }
        return RGBA(min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1), min(max(a, 0), 1))
    }

    /// A shadow colour, honouring the web's `shadow.opacity` override (`rgb(from <color> r g b / <opacity>)`).
    public static func shadow(color: String, opacity: Double?) -> RGBA? {
        guard let c = parse(color) else { return nil }
        return opacity.map { c.withAlpha($0) } ?? c
    }
}
