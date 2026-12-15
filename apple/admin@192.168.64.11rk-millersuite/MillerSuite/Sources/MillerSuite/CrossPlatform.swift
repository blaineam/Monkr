import Foundation

/// iOS side of the Ultimate cross-platform link. The worker sees the signed transaction only; it keeps the
/// Apple original transaction id and a hash of a device secret, nothing personal.
public struct LinkCode: Equatable, Sendable, Decodable {
    public var code: String
    public var expiresInSeconds: Int
}

public protocol SuiteTransport: Sendable {
    func post(path: String, json: [String: String]) async throws -> Data
}

public struct SuiteLinkClient: Sendable {
    private let transport: SuiteTransport
    public init(transport: SuiteTransport) { self.transport = transport }

    /// Ask the worker for a short code to type or scan on the Windows/Android device.
    /// Only an Ultimate entitlement may link; the worker checks with the App Store Server API.
    public func startLink(for entitlement: SuiteEntitlement) async throws -> LinkCode {
        guard entitlement.tier == .ultimate else { throw SuiteError.notASuiteProduct(entitlement.productID) }
        let data = try await transport.post(path: "/suite/link", json: ["jws": entitlement.transactionJWS])
        struct Wire: Decodable { var code: String; var ttl: Int }
        let w = try JSONDecoder().decode(Wire.self, from: data)
        return LinkCode(code: w.code, expiresInSeconds: w.ttl)
    }

    public func unlink(linkID: String, for entitlement: SuiteEntitlement) async throws {
        _ = try await transport.post(path: "/suite/unlink", json: ["jws": entitlement.transactionJWS, "linkId": linkID])
    }
}
