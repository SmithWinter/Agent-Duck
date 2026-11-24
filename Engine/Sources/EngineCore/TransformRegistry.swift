import EngineQuirks
import Foundation

/// The set of transforms the engine will run, validated at construction.
///
/// Spec: `docs/specs/transform-contract.md` §6 — a transform that cannot say what
/// "correct" means for its own output is a guess written to the user's disk. The
/// registry refuses to hold one, so the check happens once at startup rather than
/// once per file.
public struct TransformRegistry: Sendable {
    public let transforms: [any Transform]

    public init(_ transforms: [any Transform]) throws {
        var seen = Set<TransformID>()
        for transform in transforms {
            guard seen.insert(transform.id).inserted else {
                throw TransformContractViolation.duplicateID(transform.id)
            }

            let missing = TransformRegistry.missingPostConditions(transform)
            guard missing.isEmpty else {
                throw TransformContractViolation.missingPostConditions(
                    id: transform.id,
                    missing: missing
                )
            }

            let fraction = TransformRunner.declaredFraction(transform)
            guard fraction > 0, fraction <= TransformRunner.maximumBudgetFraction else {
                throw TransformContractViolation.budgetTooLarge(
                    id: transform.id,
                    fraction: fraction
                )
            }
        }
        self.transforms = transforms
    }

    /// The seven quirk transforms. Throws rather than trapping: a broken registry
    /// is a bug in this package, and a test asserts it does not throw.
    public static func standard() throws -> TransformRegistry {
        try TransformRegistry(Transforms.all)
    }

    public func transform(_ id: TransformID) -> (any Transform)? {
        transforms.first { $0.id == id }
    }

    /// The quirk record that justifies a transform, if there is one.
    public func quirk(for id: TransformID) -> Quirk? {
        Quirks.quirk(forTransform: id.rawValue)
    }

    static func missingPostConditions(_ transform: some Transform) -> [String] {
        let conditions = transform.postConditions
        var missing: [String] = []
        if !conditions.contains(where: { if case .parses = $0 { return true } else { return false } }) {
            missing.append("parses")
        }
        if !conditions.contains(.idempotent) {
            missing.append("idempotent")
        }
        if !conditions.contains(where: { if case .diffBudget = $0 { return true } else { return false } }) {
            missing.append("diffBudget")
        }
        return missing
    }
}
