import Foundation

/// Any JSON value. Used to carry fields native does not model yet, so a `.monkr` round-trips untouched.
public enum JSONValue: Codable, Equatable, Sendable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v):
            // Whole numbers go out as integers, as JSON.stringify would write them.
            if v.rounded() == v, abs(v) < 1e15 { try c.encode(Int64(v)) } else { try c.encode(v) }
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }

    public var double: Double? { if case .number(let v) = self { v } else { nil } }
    public var string: String? { if case .string(let v) = self { v } else { nil } }
    public var bool: Bool? { if case .bool(let v) = self { v } else { nil } }
    public var object: [String: JSONValue]? { if case .object(let v) = self { v } else { nil } }
    public var array: [JSONValue]? { if case .array(let v) = self { v } else { nil } }
}

extension Dictionary where Key == String, Value == JSONValue {
    func double(_ k: String, _ d: Double) -> Double { self[k]?.double ?? d }
    func string(_ k: String, _ d: String) -> String { self[k]?.string ?? d }
    func optString(_ k: String) -> String? { self[k]?.string }
    func bool(_ k: String, _ d: Bool) -> Bool { self[k]?.bool ?? d }
    func obj(_ k: String) -> [String: JSONValue] { self[k]?.object ?? [:] }
    /// A copy of the dictionary without the keys a typed model owns: what is left is the "extras".
    func without(_ keys: Set<String>) -> [String: JSONValue] { filter { !keys.contains($0.key) } }
}
