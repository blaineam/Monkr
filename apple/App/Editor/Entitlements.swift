import Foundation
import Observation
import SwiftUI
import MonkrKit

/// Which optional extras are unlocked. The Miller Suite layer (App/Suite, built only when the package is linked)
/// calls `apply(isPro:)`; without it nothing paid is unlocked and every paid control explains itself instead
/// of failing. The free tier never depends on this.
@MainActor @Observable
final class Entitlements {
    static let shared = Entitlements()
    private(set) var unlocked: Set<ProFeature> = []
    private(set) var hasRefreshed = false

    /// Set by the Suite layer; nil in builds without it (then no upgrade button is shown).
    var makePaywall: (@MainActor () -> AnyView)?

    var canOfferUpgrade: Bool { makePaywall != nil }
    func has(_ f: ProFeature) -> Bool { unlocked.contains(f) }
    func missing(_ needed: Set<ProFeature>) -> Set<ProFeature> { needed.subtracting(unlocked) }
    var isPro: Bool { unlocked.isSuperset(of: ProFeature.allCases) }

    /// One Suite or own purchase unlocks every optional extra; they are not sold piecemeal.
    func apply(isPro: Bool) {
        hasRefreshed = true
        unlocked = isPro ? Set(ProFeature.allCases) : []
    }

    /// For tests.
    func setUnlocked(_ s: Set<ProFeature>) { unlocked = s }
}
