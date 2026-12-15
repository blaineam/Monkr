import Foundation
import CryptoKit
@testable import MillerSuite

/// Trusts exactly one key, standing in for Apple's chain (chain validation itself needs real certificates).
struct StubTrust: SuiteTrust {
    let key: P256.Signing.PublicKey
    func leafKey(chain: [Data], at date: Date) throws -> P256.Signing.PublicKey { key }
}
struct DistrustTrust: SuiteTrust {
    func leafKey(chain: [Data], at date: Date) throws -> P256.Signing.PublicKey { throw SuiteError.untrustedChain }
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let day: TimeInterval = 86_400

struct Signer {
    let key = P256.Signing.PrivateKey()
    var trust: StubTrust { StubTrust(key: key.publicKey) }

    func jws(_ payload: [String: Any], alg: String = "ES256", key signing: P256.Signing.PrivateKey? = nil) -> String {
        let header = try! JSONSerialization.data(withJSONObject: ["alg": alg, "x5c": ["AAAA", "BBBB"]])
        let body = try! JSONSerialization.data(withJSONObject: payload)
        let input = Base64URL.encode(header) + "." + Base64URL.encode(body)
        let sig = try! (signing ?? key).signature(for: Data(input.utf8))
        return input + "." + Base64URL.encode(sig.rawRepresentation)
    }

    func transaction(bundle: String = "org.example.ExampleUtil", product: String? = nil, tier: String = "suite",
                     original: String = "1000", expires: Date, revoked: Date? = nil, env: String = "Production") -> String {
        var p: [String: Any] = ["bundleId": bundle, "productId": product ?? "\(bundle).suite.\(tier).yearly",
                                "originalTransactionId": original, "expiresDate": expires.timeIntervalSince1970 * 1000, "environment": env]
        if let revoked { p["revocationDate"] = revoked.timeIntervalSince1970 * 1000 }
        return jws(p)
    }

    func renewal(original: String = "1000", renews: Bool, grace: Date? = nil) -> String {
        var p: [String: Any] = ["originalTransactionId": original, "autoRenewStatus": renews ? 1 : 0]
        if let grace { p["gracePeriodExpiresDate"] = grace.timeIntervalSince1970 * 1000 }
        return jws(p)
    }

    func verifier(bundles: Set<String> = ["org.example.ExampleUtil", "org.example.Blip", "org.example.parlor"],
                  envs: Set<SuiteEnvironment> = [.production]) -> SuiteVerifier {
        SuiteVerifier(trust: trust, allowedBundleIDs: bundles, acceptedEnvironments: envs)
    }
}

let testCatalog = SuiteCatalog(families: ["org.example.ExampleUtil": .utility, "org.example.Blip": .utility, "org.example.parlor": .game])

struct StubOwn: SuiteOwnSource {
    var pairs: [SuiteJWSPair]
    func currentTransactions() async -> [SuiteJWSPair] { pairs }
}
struct StubApp: SuiteAppEntitlement {
    var appID: String; var own = false
    var ownProductIDs: [String] { [] }
    func hasOwnEntitlement() async -> Bool { own }
}
