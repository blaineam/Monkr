import Foundation

/// A Miller Suite subscription tier. Subscription only; there is no lifetime tier.
public enum SuiteTier: String, Codable, CaseIterable, Sendable, Comparable {
    case suite, playerWon = "playerwon", ultimate

    public static func < (a: SuiteTier, b: SuiteTier) -> Bool { a.rank < b.rank }
    private var rank: Int { switch self { case .suite: 0; case .playerWon: 1; case .ultimate: 2 } }

    /// Whether this tier unlocks apps of `family`.
    public func covers(_ family: AppFamily) -> Bool {
        switch (self, family) {
        case (_, .excluded): false
        case (.ultimate, _): true
        case (.suite, .utility): true
        case (.playerWon, .game): true
        default: false
        }
    }
}

/// App-specific benefits a tier carries beyond "unlock the app's paid features".
public enum SuiteBenefit: Sendable {
    /// Neon Club benefits inside Parlor. Owner said Player Won grants them but hedged ("i think"): unconfirmed.
    /// The Neon Club products themselves stay Parlor-only and are not part of the Suite.
    case neonClub

    public func isGranted(by tier: SuiteTier) -> Bool {
        switch self { case .neonClub: tier == .playerWon || tier == .ultimate }
    }
}

public enum AppFamily: String, Codable, Sendable { case utility, game, excluded }

public enum SuitePeriod: String, Codable, Sendable { case monthly, yearly }

/// Maps bundle ids to families. Scripture Alone is excluded in code, always, whatever is injected.
public struct SuiteCatalog: Sendable {
    public var families: [String: AppFamily]
    public init(families: [String: AppFamily] = [:]) { self.families = families }

    /// Free forever by licensing; never covered, never sold.
    public static func isForeverFree(_ bundleID: String) -> Bool {
        bundleID.lowercased().filter { $0.isLetter || $0.isNumber }.contains("scripturealone")
    }

    /// Registry file shape: `{"games": ["<bundle id>", ...], "utilities": ["<bundle id>", ...]}`.
    /// The real list is private to the owner and ships with each app, never in this public package.
    public struct Registry: Codable, Sendable { public var games: [String]; public var utilities: [String] }

    public init(registry: Registry) {
        var f: [String: AppFamily] = [:]
        for id in registry.utilities { f[id] = .utility }
        for id in registry.games { f[id] = .game }
        self.init(families: f)
    }

    public init(registryJSON data: Data) throws {
        self.init(registry: try JSONDecoder().decode(Registry.self, from: data))
    }

    public func family(of bundleID: String) -> AppFamily? {
        if Self.isForeverFree(bundleID) { return .excluded }
        return families[bundleID]
    }

    /// Bundle ids that may have sold a suite subscription.
    public var sellingBundleIDs: Set<String> {
        Set(families.filter { $0.value != .excluded && !Self.isForeverFree($0.key) }.keys)
    }
}

/// `<bundle id>.suite.<tier>.<period>`
public struct SuiteProductID: Equatable, Sendable {
    public let bundleID: String, tier: SuiteTier, period: SuitePeriod
    public init(bundleID: String, tier: SuiteTier, period: SuitePeriod) {
        self.bundleID = bundleID; self.tier = tier; self.period = period
    }
    /// ASC product ids allow only letters, digits, underscores and periods, so hyphens in a bundle id become underscores.
    public static func safe(_ bundleID: String) -> String { bundleID.replacingOccurrences(of: "-", with: "_") }
    public var string: String { "\(Self.safe(bundleID)).suite.\(tier.rawValue).\(period.rawValue)" }
    /// Does this product belong to the app with this (real) bundle id?
    public func belongs(to realBundleID: String) -> Bool { Self.safe(bundleID) == Self.safe(realBundleID) }

    public static func parse(_ id: String) -> SuiteProductID? {
        let parts = id.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 5, parts[parts.count - 3] == "suite",
              let tier = SuiteTier(rawValue: parts[parts.count - 2]),
              let period = SuitePeriod(rawValue: parts[parts.count - 1]) else { return nil }
        let bundle = parts.dropLast(3).joined(separator: ".")
        guard !bundle.isEmpty, !parts.dropLast(3).contains("") else { return nil }
        return SuiteProductID(bundleID: bundle, tier: tier, period: period)
    }

    /// Tiers an app of `family` offers for sale.
    public static func sellable(in family: AppFamily) -> [SuiteTier] {
        switch family { case .utility: [.suite, .ultimate]; case .game: [.playerWon, .ultimate]; case .excluded: [] }
    }
}
