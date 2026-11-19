import EngineManifest
import Foundation

/// A JSON object under construction, so call sites read as a list of fields
/// rather than nested enum cases.
///
/// The value type itself lives in `EngineManifest` — see the note there for why.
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
