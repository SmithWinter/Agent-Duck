import Foundation

/// A JSON value with **ordered** object keys.
///
/// `JSONEncoder` is not used here on purpose. The wire format is read by a human
/// in a terminal as often as by the app, and a stable field order makes two runs
/// diffable. It also keeps the encoder free of Foundation's optional handling,
/// which silently drops a key when a value is nil — the contract needs to know
/// the difference between "absent" and "present but empty".
public enum JSONValue: Sendable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case object([(String, JSONValue)])
    case array([JSONValue])

    /// One line, no trailing newline. The caller adds the newline so a write is
    /// a single syscall.
    public func serialized() -> String {
        switch self {
        case .string(let value):
            return JSONValue.quote(value)
        case .int(let value):
            return String(value)
        case .bool(let value):
            return value ? "true" : "false"
        case .object(let pairs):
            let body = pairs.map { "\(JSONValue.quote($0.0)):\($0.1.serialized())" }
            return "{\(body.joined(separator: ","))}"
        case .array(let items):
            return "[\(items.map { $0.serialized() }.joined(separator: ","))]"
        }
    }

    /// RFC 8259 string escaping. Non-ASCII is left as UTF-8: the contract says
    /// UTF-8 without BOM, and escaping it would make a Vietnamese message
    /// unreadable in the log for no gain.
    static func quote(_ value: String) -> String {
        var out = "\""
        out.reserveCapacity(value.utf8.count + 2)
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
        return out
    }
}

/// A JSON object under construction, so call sites read as a list of fields
/// rather than nested enum cases.
public struct JSONObject: Sendable {
    private var pairs: [(String, JSONValue)] = []

    public init() {}

    /// Appends a field. `nil` appends nothing — that is how an optional field
    /// stays absent instead of becoming `null`.
    @discardableResult
    public mutating func field(_ name: String, _ value: String?) -> Self {
        if let value { pairs.append((name, .string(value))) }
        return self
    }

    @discardableResult
    public mutating func field(_ name: String, _ value: Int?) -> Self {
        if let value { pairs.append((name, .int(value))) }
        return self
    }

    @discardableResult
    public mutating func field(_ name: String, _ value: Bool?) -> Self {
        if let value { pairs.append((name, .bool(value))) }
        return self
    }

    @discardableResult
    public mutating func field(_ name: String, _ value: JSONValue?) -> Self {
        if let value { pairs.append((name, value)) }
        return self
    }

    public var value: JSONValue { .object(pairs) }
}
