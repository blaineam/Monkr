import Foundation

/// Everything an app injects so the Miller Suite paywall looks native to that app. Colours are hex strings so a theme is
/// plain data (Sendable, testable, serialisable) and so the house rule can be enforced in code: no yellow, gold or amber.
public struct SuiteTheme: Sendable, Equatable {
    public enum Motion: Sendable { case full, subtle, none }
    public enum Surface: Sendable { case solid, glass }

    public var background: [String]          // 1 colour = flat, 2+ = top-to-bottom gradient
    public var surface: String               // plan cards and feature rows
    public var surfaceStroke: String
    public var accent: [String]              // CTA, selection, highlights (1 or more stops)
    public var textPrimary: String
    public var textSecondary: String
    public var onAccent: String              // text on the accent CTA
    public var cornerRadius: Double
    public var surfaceStyle: Surface
    public var motion: Motion
    public var haptics: Bool
    /// Font design for titles and prices; each app keeps its own voice.
    public var titleDesign: Design
    public var bodyDesign: Design
    public enum Design: Sendable { case standard, rounded, serif, monospaced }

    public init(background: [String], surface: String, surfaceStroke: String, accent: [String], textPrimary: String,
                textSecondary: String, onAccent: String = "#FFFFFF", cornerRadius: Double = 18, surfaceStyle: Surface = .solid,
                motion: Motion = .full, haptics: Bool = true, titleDesign: Design = .rounded, bodyDesign: Design = .standard) {
        self.background = background; self.surface = surface; self.surfaceStroke = surfaceStroke; self.accent = accent
        self.textPrimary = textPrimary; self.textSecondary = textSecondary; self.onAccent = onAccent
        self.cornerRadius = cornerRadius; self.surfaceStyle = surfaceStyle; self.motion = motion; self.haptics = haptics
        self.titleDesign = titleDesign; self.bodyDesign = bodyDesign
    }

    /// House rule: never yellow, gold or amber. Returns the offending hex values (empty = fine).
    public var forbiddenColors: [String] {
        (background + [surface, surfaceStroke] + accent + [textPrimary, textSecondary, onAccent]).filter(SuiteTheme.isYellowish)
    }

    static func isYellowish(_ hex: String) -> Bool {
        guard let (r, g, b) = rgb(hex) else { return false }
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        guard d > 0.12, mx > 0.35, d / mx > 0.35 else { return false }       // grey/dark/pastel-less colours are fine
        var h: Double
        if mx == r { h = (g - b) / d } else if mx == g { h = 2 + (b - r) / d } else { h = 4 + (r - g) / d }
        h = (h * 60).truncatingRemainder(dividingBy: 360); if h < 0 { h += 360 }
        return h >= 32 && h <= 68                                           // amber/orange-yellow through yellow-lime
    }

    static func rgb(_ hex: String) -> (Double, Double, Double)? {
        var s = hex.trimmingCharacters(in: .whitespaces); if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        return (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
    }

    /// Neutral dark fallback so an app without a theme still looks designed (blue, no yellow).
    public static let neutralDark = SuiteTheme(background: ["#0B1020", "#161B33"], surface: "#1B2140", surfaceStroke: "#2B3360",
                                               accent: ["#4F7CFF", "#7A5CFF"], textPrimary: "#F4F6FF", textSecondary: "#A9B0D0")
    public static let neutralLight = SuiteTheme(background: ["#F5F7FF", "#E8ECFF"], surface: "#FFFFFF", surfaceStroke: "#D5DBF5",
                                                accent: ["#3E63E8", "#6A4FE0"], textPrimary: "#0F1430", textSecondary: "#555C80")
}

/// What the paywall says; the app supplies its own voice, artwork and feature previews.
public struct SuitePaywallContent {
    public struct Feature: Identifiable {
        public let id = UUID()
        public var title: String, detail: String, symbol: String
        #if canImport(SwiftUI)
        public var preview: AnyViewBox?
        public init(title: String, detail: String, symbol: String, preview: AnyViewBox? = nil) {
            self.title = title; self.detail = detail; self.symbol = symbol; self.preview = preview
        }
        #else
        public init(title: String, detail: String, symbol: String) { self.title = title; self.detail = detail; self.symbol = symbol }
        #endif
    }
    public var appName: String
    public var headline: String            // the pitch, in the app's voice
    public var covers: String              // one sentence: what the subscription unlocks, here and elsewhere
    public var features: [Feature]
    public var supportNote: String         // the optional-support note in the app's own voice (defaults to the standard one)
    public var termsURL: URL?, privacyURL: URL?
    #if canImport(SwiftUI)
    public var hero: AnyViewBox?           // app artwork or a live preview of the paid features
    public init(appName: String, headline: String, covers: String, features: [Feature], hero: AnyViewBox? = nil,
                supportNote: String = SuiteCopy.supportNote, termsURL: URL? = nil, privacyURL: URL? = nil) {
        self.appName = appName; self.headline = headline; self.covers = covers; self.features = features
        self.hero = hero; self.supportNote = supportNote; self.termsURL = termsURL; self.privacyURL = privacyURL
    }
    #else
    public init(appName: String, headline: String, covers: String, features: [Feature],
                supportNote: String = SuiteCopy.supportNote, termsURL: URL? = nil, privacyURL: URL? = nil) {
        self.appName = appName; self.headline = headline; self.covers = covers; self.features = features
        self.supportNote = supportNote; self.termsURL = termsURL; self.privacyURL = privacyURL
    }
    #endif
}

/// "Save 34%": yearly vs twelve months, from real StoreKit prices. nil when it is not a saving.
public func suiteSavingsPercent(monthly: Decimal, yearly: Decimal) -> Int? {
    guard monthly > 0, yearly > 0 else { return nil }
    let full = monthly * 12
    guard yearly < full else { return nil }
    let pct = NSDecimalNumber(decimal: (full - yearly) / full * 100).doubleValue
    let rounded = Int(pct.rounded())
    return rounded >= 1 ? rounded : nil
}
