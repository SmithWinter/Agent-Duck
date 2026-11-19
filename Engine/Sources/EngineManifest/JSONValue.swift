import Foundation

/// A JSON value with **ordered** object keys.
///
/// This lives in `EngineManifest` rather than `EngineCore` because it is a
/// document type: the manifest has to survive a parse/serialise round trip with
/// its unknown fields intact, and the wire encoder in `EngineCore` needs the same
/// tree. `EngineCore` already depends on this module, so there is one type
/// instead of two that drift.
///
/// `JSONEncoder` is not used: the wire format is read by a human in a terminal as
/// often as by the app, and a stable field order makes two runs diffable. It also
/// keeps the encoder free of Foundation's optional handling, which silently drops
/// a key when a value is nil — the contract needs to know the difference between
/// "absent" and "present but empty".
public enum JSONValue: Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([(String, JSONValue)])

    /// One line, no trailing newline. The caller adds the newline so a write is
    /// a single syscall.
    public func serialized() -> String {
        switch self {
        case .null:
            return "null"
        case .bool(let value):
            return value ? "true" : "false"
        case .int(let value):
            return String(value)
        case .double(let value):
            return JSONValue.format(value)
        case .string(let value):
            return JSONValue.quote(value)
        case .array(let items):
            return "[\(items.map { $0.serialized() }.joined(separator: ","))]"
        case .object(let pairs):
            let body = pairs.map { "\(JSONValue.quote($0.0)):\($0.1.serialized())" }
            return "{\(body.joined(separator: ","))}"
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

    /// JSON has no infinity or NaN, so a non-finite double cannot be written.
    /// Emitting `null` keeps the document parseable instead of producing a line
    /// no reader accepts.
    static func format(_ value: Double) -> String {
        guard value.isFinite else { return "null" }
        if value == value.rounded(), abs(value) < 1e15 {
            return String(Int(value))
        }
        return String(value)
    }
}

// MARK: - Reading

extension JSONValue {
    public subscript(key: String) -> JSONValue? {
        guard case .object(let pairs) = self else { return nil }
        return pairs.first { $0.0 == key }?.1
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value) where value == value.rounded(): return Int(value)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let items) = self { return items }
        return nil
    }

    public var objectValue: [(String, JSONValue)]? {
        if case .object(let pairs) = self { return pairs }
        return nil
    }

    /// Every string in an array, skipping anything that is not a string. A
    /// hand-edited manifest produces mixed arrays, and dropping the bad element
    /// is better than failing the whole parse.
    public var stringArray: [String] {
        (arrayValue ?? []).compactMap(\.stringValue)
    }

    /// An object whose values are strings, which is the shape of `icons` and
    /// `default_icon`.
    public var stringMap: [String: String] {
        guard case .object(let pairs) = self else { return [:] }
        var out: [String: String] = [:]
        for (key, value) in pairs {
            if let string = value.stringValue { out[key] = string }
        }
        return out
    }
}

// MARK: - Bridging from JSONSerialization

extension JSONValue {
    /// Converts a `JSONSerialization` result.
    ///
    /// The `NSNumber` dance is not optional: Foundation bridges `true` to
    /// `NSNumber`, so a naive `as? Bool` check would turn every `1` into `true`
    /// and every `0` into `false`.
    static func from(_ any: Any) throws -> JSONValue {
        if any is NSNull { return .null }
        if let number = any as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return .bool(number.boolValue)
            }
            let type = String(cString: number.objCType)
            if type == "d" || type == "f" {
                return .double(number.doubleValue)
            }
            return .int(number.intValue)
        }
        if let string = any as? String { return .string(string) }
        if let array = any as? [Any] {
            return .array(try array.map { try JSONValue.from($0) })
        }
        if let object = any as? [String: Any] {
            // `JSONSerialization` gives no order, so sort: a stable order is what
            // makes a round trip comparable and a diff readable.
            return .object(try object.keys.sorted().map { ($0, try JSONValue.from(object[$0]!)) })
        }
        throw JSONCError.unsupportedValue(String(describing: type(of: any)))
    }
}
