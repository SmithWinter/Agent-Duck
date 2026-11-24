import EngineQuirks
import Foundation

/// The only place the three post-conditions are enforced.
///
/// Spec: `docs/specs/transform-contract.md` §2. `run` takes no URL and returns
/// no file handle, so it **cannot** write: the caller writes only after `run`
/// returns. That is the structural form of "do not write what does not parse",
/// not a promise in a document.
public struct TransformRunner: Sendable {
    /// The default and the ceiling. A transform may ask for less; the registry
    /// refuses anything larger.
    public static let maximumBudgetFraction = 0.05

    public init() {}

    /// The byte budget actually enforced for one file, and the value reported as
    /// `budgetBytes`.
    ///
    /// The 5% rule exists to catch a pattern that ate a large file. On a small
    /// file 5% is a handful of bytes, which would reject every legitimate
    /// rewrite — a 26-byte fixture with one 40-byte replacement is 150%. So the
    /// quirk record's declared allowance is a **floor**, not a ceiling: the
    /// larger of the two wins, because the smaller one would be wrong. On a large
    /// file the fraction dominates and the floor is irrelevant.
    public static func effectiveBudget(
        fileSize: Int,
        fraction: Double,
        quirkBudget: Int?
    ) -> Int {
        let byFraction = Int(Double(fileSize) * min(fraction, maximumBudgetFraction))
        guard let quirkBudget else { return byFraction }
        return max(byFraction, quirkBudget)
    }

    public func run(
        _ transform: some Transform,
        on input: TransformInput,
        quirkBudget: Int? = nil
    ) throws -> TransformOutput {
        guard transform.appliesWhen(input) else {
            return TransformOutput.unchanged(input)
        }

        // The quirk record is the default source of the allowance, so a caller
        // cannot accidentally run a transform with no budget at all.
        let allowance = quirkBudget ?? Quirks.quirk(forTransform: transform.id.rawValue)?.budgetBytes

        let output = try transform.apply(input)

        if output.changes.isEmpty {
            guard output.bytes == input.bytes else {
                throw TransformContractViolation.unreportedChange(path: input.path)
            }
            return output
        }

        // 1. Diff budget. Cheapest check, and it catches the catastrophic case —
        //    a pattern that matched a whole minified bundle — before anything
        //    else looks at the bytes.
        let fraction = Self.declaredFraction(transform)
        let budget = Self.effectiveBudget(
            fileSize: input.bytes.count,
            fraction: fraction,
            quirkBudget: allowance
        )
        let changed = output.changes.reduce(0) { $0 + $1.range.count }
        if changed > budget {
            throw TransformRejection.diffBudgetExceeded(
                path: input.path,
                fraction: Double(changed) / Double(max(input.bytes.count, 1)),
                changed: changed,
                budget: budget
            )
        }

        // 2. Parse check. `unavailable` is not a pass: the rewrite is reported as
        //    a degradation, because a rewrite nobody checked must not be reported
        //    as verified.
        var degradations = output.degradations
        switch ParseCheck.check(output.bytes, language: input.language) {
        case .ok:
            break
        case .failed(let offset, _):
            throw TransformRejection.doesNotParse(path: input.path, offset: offset)
        case .unavailable(let reason):
            degradations.append(
                Degradation(reason: "PARSE_CHECK_UNAVAILABLE", detail: reason)
            )
        }

        // 3. Idempotency. `apply` is pure, so a second call on the output must
        //    find nothing left to do.
        let second = try transform.apply(input.replacing(bytes: output.bytes))
        if !second.changes.isEmpty || second.bytes != output.bytes {
            throw TransformRejection.notIdempotent(
                path: input.path,
                secondPassChanges: second.changes.count
            )
        }

        return TransformOutput(
            bytes: output.bytes,
            changes: output.changes,
            degradations: degradations
        )
    }

    static func declaredFraction(_ transform: some Transform) -> Double {
        for condition in transform.postConditions {
            if case .diffBudget(let fraction) = condition { return fraction }
        }
        return maximumBudgetFraction
    }
}
