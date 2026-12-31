import Foundation

/// App Store product identifiers. Ids only: prices come from StoreKit at run time and are never in this repo.
/// The Suite and Ultimate plans (`<bundle>.suite.<tier>.<period>`) are listed by the MillerSuite package.
enum MonkrProducts {
    static let bundleID = "com.blainemiller.Monkr"
    /// Monkr's own standalone plans, in the same subscription group as the Suite plans.
    static let monthlyID = "\(bundleID).pro.monthly"
    static let yearlyID = "\(bundleID).pro.yearly"
    static let subscriptionIDs = [monthlyID, yearlyID]
    /// The one-time unlock.
    static let lifetimeID = "\(bundleID).lifetime"
    static var ownIDs: [String] { [lifetimeID] + subscriptionIDs }
}
