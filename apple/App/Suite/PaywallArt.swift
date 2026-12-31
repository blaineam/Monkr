//
//  PaywallArt.swift
//
//  Small helpers every app's paywall uses. Goes into the app, not into the shared package: the package is public and names no apps.
//

#if canImport(MillerSuite)
import SwiftUI
import MillerSuite

/// One picture for a phone-width frame and one for a wide one, so nothing important is cropped on iPad or Mac.
struct PaywallPicture: View {
    let narrow: String, wide: String
    var focus: Alignment = .center
    var from: CGFloat = 520
    var body: some View {
        GeometryReader { g in SuiteFill(Image(g.size.width >= from ? wide : narrow), focus: focus).frame(width: g.size.width, height: g.size.height) }
    }
}

/// The icons in a bundle's picture, read from the registry the app already ships, so a picture can only show apps the plan covers.
/// `SuiteIconWall` never draws an icon twice, this app's own included (owner rule, Dec 30, 2026).
@MainActor enum PaywallBundles {
    private static let registry: SuiteCatalog.Registry? = Bundle.main.url(forResource: "MillerSuiteRegistry", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(SuiteCatalog.Registry.self, from: $0) }

    static func ids(_ tier: SuiteTier) -> [String] {
        let games = registry?.games ?? [], utilities = registry?.utilities ?? []
        switch tier {
        case .playerWon: return games
        case .suite: return utilities
        case .ultimate:
            // One of each in turn, so both kinds show near the middle.
            return (0..<max(games.count, utilities.count)).flatMap { i in [utilities, games].compactMap { i < $0.count ? $0[i] : nil } }
        }
    }

    static func wall(_ tier: SuiteTier, own: String, colors: [Color]) -> SuiteIconWall {
        // Leaves out an app without a picture instead of showing an empty place.
        func icon(_ id: String) -> SuiteAppIcon? {
            #if canImport(UIKit)
            guard let picture = UIImage(named: "SuiteIcon-\(id)") else { return nil }
            return SuiteAppIcon(id: id, image: Image(uiImage: picture))
            #else
            guard let picture = NSImage(named: "SuiteIcon-\(id)") else { return nil }
            return SuiteAppIcon(id: id, image: Image(nsImage: picture))
            #endif
        }
        return SuiteIconWall(own: icon(own), others: ids(tier).compactMap(icon), colors: colors)
    }
}
#endif
