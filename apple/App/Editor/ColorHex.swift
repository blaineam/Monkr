import SwiftUI
import MonkrKit
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

extension Color {
    /// From a CSS colour string (`#rrggbb`, `rgba(...)`); falls back to black.
    init(css: String) {
        let c = CSSColor.parse(css) ?? RGBA(0, 0, 0)
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
    }

    /// `#rrggbb` (alpha dropped) in sRGB.
    var hexString: String {
        let (r, g, b, _) = rgba
        func h(_ v: Double) -> String { String(format: "%02x", Int((min(max(v, 0), 1) * 255).rounded())) }
        return "#" + h(r) + h(g) + h(b)
    }

    /// `rgba(r, g, b, a)` as the web stores shadow and glow colours.
    var cssString: String {
        let (r, g, b, a) = rgba
        return "rgba(\(Int((r * 255).rounded())), \(Int((g * 255).rounded())), \(Int((b * 255).rounded())), \(String(format: "%.2f", a)))"
    }

    private var rgba: (Double, Double, Double, Double) {
        #if canImport(AppKit)
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent), Double(c.alphaComponent))
        #else
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
        #endif
    }
}
