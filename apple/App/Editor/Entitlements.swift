import Foundation
import Observation
import MonkrKit

/// Which optional extras are unlocked. The Miller Suite wiring replaces `unlocked` with the real entitlement
/// check; until then nothing paid is unlocked and every paid control explains itself instead of failing.
@MainActor @Observable
final class Entitlements {
    static let shared = Entitlements()
    private(set) var unlocked: Set<ProFeature> = []

    func has(_ f: ProFeature) -> Bool { unlocked.contains(f) }
    func missing(_ needed: Set<ProFeature>) -> Set<ProFeature> { needed.subtracting(unlocked) }

    /// For tests and the Suite integration.
    func setUnlocked(_ s: Set<ProFeature>) { unlocked = s }
}
