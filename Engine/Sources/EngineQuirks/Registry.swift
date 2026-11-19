import Foundation

/// The Safari quirk registry: data, not code.
///
/// Spec: `docs/architecture/transform-registry.md` and
/// `docs/specs/compatibility-model.md`.
///
/// Phase A ships no registry. Every transform the engine performs must be
/// traceable to a record here, because the `transform` event's `quirk` field and
/// its `budgetBytes` both come from the record.
public enum Quirks {
    public static let implemented = false
}
