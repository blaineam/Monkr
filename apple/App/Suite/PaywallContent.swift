//
//  PaywallContent.swift
//  Monkr
//
//  What Monkr's paywall shows. Buying stays in the app's own store.
//

#if canImport(MillerSuite)
import SwiftUI
import MillerSuite

extension SuiteShowcaseStyle {
    static let monkr = SuiteShowcaseStyle(always: .dark, SuiteTheme(background: ["#0B0614", "#1C0E33"], surface: "#26143F", surfaceStroke: "#44355A", accent: ["#C22A86", "#7A34DB"],
                                  textPrimary: "#ffffff", textSecondary: "#D3BFE6", titleDesign: .standard))
}

extension SuiteShowcaseContent {
    /// Every feature here is one `ExportPolicy` really holds back in the app. Chained animations, batch render and an iCloud library are
    /// named in `ProFeature` but the app has no control for them yet, so the screen doesn't sell them.
    @MainActor static func monkr() -> SuiteShowcaseContent {
        func picture(_ name: String, from: CGFloat = 520) -> AnyViewBox { AnyViewBox(PaywallPicture(narrow: "Paywall-\(name)", wide: "Paywall-\(name)-wide", from: from)) }
        return SuiteShowcaseContent(
            appName: "Monkr",
            headline: String(localized: "Mockups that\nlook the part"),
            subheadline: String(localized: "Export in 4K, turn phones in 3D and keep the background clear."),
            hero: picture("hero"),
            sections: [
                .card(.init(title: String(localized: "Video in 4K"),
                            detail: String(localized: "Smooth at 60 frames a second, with HEVC for smaller files."),
                            artHeight: 200, art: picture("video-in-4k"))),
                .pair(.init(title: String(localized: "Clear backgrounds"), detail: String(localized: "Export video with nothing behind the device."), artHeight: 168, art: picture("clear-backgrounds", from: 300)),
                      .init(title: String(localized: "Larger pictures"), detail: String(localized: "Export stills at 3×, or past 4,096 pixels."), artHeight: 168, art: picture("larger-pictures", from: 300))),
                .card(.init(title: String(localized: "Phones in 3D"),
                            detail: String(localized: "Turn a phone to any angle, front or back, and export it as a picture or video."),
                            artHeight: 200, art: picture("phones-in-3d"))),
            ],
            featured: MonkrProducts.subscriptionIDs + [MonkrProducts.lifetimeID],
            preselected: MonkrProducts.yearlyID,
            bundlesTitle: String(localized: "Or unlock every app I make"),
            bundles: [
                .init(tier: .suite, title: String(localized: "Miller Suite"), detail: String(localized: "Monkr and every utility."),
                      art: AnyViewBox(PaywallBundles.wall(.suite, own: MonkrProducts.bundleID, colors: [Color(red: 0.247, green: 0.420, blue: 1.000), Color(red: 0.059, green: 0.639, blue: 0.780)]))),
                .init(tier: .ultimate, title: String(localized: "Ultimate"), detail: String(localized: "Every app and every game."),
                      art: AnyViewBox(PaywallBundles.wall(.ultimate, own: MonkrProducts.bundleID, colors: [Color(red: 0.247, green: 0.420, blue: 1.000), Color(red: 0.627, green: 0.169, blue: 0.878)]))),
            ],
            freeNote: String(localized: "Free for everyone: every device and background, stills, and 1080p video."),
            supportNote: SupportNote.text,
            termsURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!,
            privacyURL: MonkrSuiteConfig.privacyURL)
    }
}
#endif
