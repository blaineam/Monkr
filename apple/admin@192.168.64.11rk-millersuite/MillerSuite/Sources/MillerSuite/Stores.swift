import Foundation
import Security
#if canImport(CloudKit)
import CloudKit
#endif

/// A place the portable entitlement is kept. Stores hold the JWS pair; none is trusted without `SuiteVerifier`.
public protocol SuiteEntitlementStore: Sendable {
    var name: String { get }
    func load() async throws -> SuiteEntitlement?
    func save(_ entitlement: SuiteEntitlement) async throws
    func clear() async throws
}

public actor InMemoryEntitlementStore: SuiteEntitlementStore {
    public nonisolated let name: String
    private var value: SuiteEntitlement?
    public var saves = 0
    public init(name: String = "memory", value: SuiteEntitlement? = nil) { self.name = name; self.value = value }
    public func load() async throws -> SuiteEntitlement? { value }
    public func save(_ e: SuiteEntitlement) async throws { value = e; saves += 1 }
    public func clear() async throws { value = nil }
}

/// Keychain item shared by every suite app through an access group (`<TeamID>.<shared group>`).
/// `synchronizable` additionally rides iCloud Keychain for people who have it on.
public struct KeychainEntitlementStore: SuiteEntitlementStore {
    public let name = "keychain"
    private let accessGroup: String?
    private let service: String
    private let synchronizable: Bool

    public init(accessGroup: String?, service: String, synchronizable: Bool = false) {
        self.accessGroup = accessGroup; self.service = service; self.synchronizable = synchronizable
    }

    private func query() -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: "current",
                                kSecAttrSynchronizable as String: synchronizable ? kCFBooleanTrue as Any : kCFBooleanFalse as Any]
        if let accessGroup { q[kSecAttrAccessGroup as String] = accessGroup }
        return q
    }

    public func load() async throws -> SuiteEntitlement? {
        var q = query(); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else { throw SuiteError.store("keychain read \(status)") }
        return try SuiteEntitlement.decode(data)
    }

    public func save(_ e: SuiteEntitlement) async throws {
        let data = try e.encoded()
        let update = SecItemUpdate(query() as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw SuiteError.store("keychain update \(update)") }
        var add = query()
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw SuiteError.store("keychain add \(status)") }
    }

    public func clear() async throws {
        let status = SecItemDelete(query() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SuiteError.store("keychain delete \(status)") }
    }
}

#if canImport(CloudKit)
/// One record, `SuiteEntitlement/current`, in the owner's private database of the shared container
/// (the suite's shared `iCloud.` container). Needs the container in every app's entitlements; never touches our servers.
public struct CloudKitEntitlementStore: SuiteEntitlementStore {
    public let name = "cloudkit"
    private let containerID: String
    public init(containerID: String) { self.containerID = containerID }

    private var recordID: CKRecord.ID { CKRecord.ID(recordName: "current") }
    private var db: CKDatabase { CKContainer(identifier: containerID).privateCloudDatabase }

    public func load() async throws -> SuiteEntitlement? {
        do {
            let record = try await db.record(for: recordID)
            guard let data = record["payload"] as? Data else { return nil }
            return try SuiteEntitlement.decode(data)
        } catch let e as CKError where e.code == .unknownItem || e.code == .zoneNotFound { return nil }
    }

    public func save(_ e: SuiteEntitlement) async throws {
        let data = try e.encoded()
        let record: CKRecord
        do { record = try await db.record(for: recordID) }
        catch let err as CKError where err.code == .unknownItem { record = CKRecord(recordType: "SuiteEntitlement", recordID: recordID) }
        record["payload"] = data as CKRecordValue
        _ = try await db.save(record)
    }

    public func clear() async throws {
        do { _ = try await db.deleteRecord(withID: recordID) } catch let e as CKError where e.code == .unknownItem {}
    }
}
#endif
