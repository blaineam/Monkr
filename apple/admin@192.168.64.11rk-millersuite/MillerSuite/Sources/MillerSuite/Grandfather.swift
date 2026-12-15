import Foundation

/// People who bought an app before it went freemium keep everything, forever. One rule for every app.
/// `originalAppVersion` from `AppTransaction` is the build number (CFBundleVersion) on iOS, tvOS, watchOS
/// and visionOS, and the marketing version string on macOS.
public enum SuiteGrandfather {
    public enum Environment: Sendable { case production, sandbox, xcode }

    /// Where the freemium cutoff sits for one app: the first build (or version) that is NOT paid up-front.
    public struct Cutoff: Sendable {
        public var firstFreeBuild: Int?
        public var firstFreeMacVersion: String?
        public init(firstFreeBuild: Int? = nil, firstFreeMacVersion: String? = nil) {
            self.firstFreeBuild = firstFreeBuild; self.firstFreeMacVersion = firstFreeMacVersion
        }
    }

    /// Pure decision, tested without StoreKit. A missing or unparsable original version never grandfathers
    /// (fail closed for the paywall, but the app's own lifetime and Suite still work).
    public static func isGrandfathered(originalAppVersion: String?, environment: Environment,
                                       onMac: Bool, cutoff: Cutoff) -> Bool {
        // Sandbox and Xcode transactions report a placeholder original version ("1.0"); never grandfather those.
        guard environment == .production, let original = originalAppVersion else { return false }
        if onMac {
            guard let cut = cutoff.firstFreeMacVersion else { return false }
            return compare(original, cut) == .orderedAscending
        }
        guard let cut = cutoff.firstFreeBuild, let build = Int(original.trimmingCharacters(in: .whitespaces)) else { return false }
        return build < cut
    }

    /// Dotted-number comparison ("2.10" > "2.9").
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }
}

#if canImport(StoreKit)
import StoreKit

extension SuiteGrandfather {
    /// Reads the device's verified AppTransaction and applies the cutoff.
    public static func check(cutoff: Cutoff) async -> Bool {
        guard let result = try? await AppTransaction.shared, case .verified(let tx) = result else { return false }
        let env: Environment
        switch tx.environment { case .production: env = .production; case .sandbox: env = .sandbox; default: env = .xcode }
        #if os(macOS)
        let mac = true
        #else
        let mac = false
        #endif
        return isGrandfathered(originalAppVersion: tx.originalAppVersion, environment: env, onMac: mac, cutoff: cutoff)
    }
}
#endif
