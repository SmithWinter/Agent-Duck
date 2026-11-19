import Foundation

/// The conversion report — the primary product of a run, not a log.
///
/// Spec: `docs/architecture/report.md` and `docs/specs/report-format.md`.
///
/// Phase A ships no writer. The `result` event's `reportPath` is required, so a
/// run cannot succeed without one; that is why the writer is a stage of its own
/// rather than a side effect of `emit`.
public enum Report {
    public static let implemented = false
}
