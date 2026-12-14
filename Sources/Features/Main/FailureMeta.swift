import Foundation

/// The failure card's context line and the text its Copy Error button carries.
/// Pure, so the three branches the card can show are pinned by tests instead of
/// by opening the window.
enum FailureMeta {
    /// The step a run stopped at, in the words the copy tables use for it. Nil
    /// for a phase outside the track (idle, failed itself), which is not a step.
    static func phaseKey(_ phase: ConvertPhase) -> String? {
        switch phase {
        case .extracting: return "main.failed.phase.extracting"
        case .reading:    return "main.failed.phase.reading"
        case .staging:    return "main.failed.phase.staging"
        case .packaging:  return "main.failed.phase.packaging"
        case .building:   return "main.failed.phase.building"
        case .installing: return "main.failed.phase.installing"
        default:          return nil
        }
    }

    /// "Stopped at Build & Sign · Exit 65" when both are known, "Exit 65" when the
    /// run failed before the track, "Stopped at Build & Sign" when there is no
    /// exit status (a deadline stop). Nil when neither is known.
    @MainActor
    static func text(phase: ConvertPhase?, exitCode: Int?, mode: AppMode) -> String? {
        let label = phase.flatMap(phaseKey).map { copy($0, mode: mode) }
        switch (label, exitCode) {
        case let (label?, code?):
            return copy("main.failed.meta.phase_exit", mode: mode, args: [label, code])
        case let (nil, code?):
            return copy("main.failed.meta.exit_only", mode: mode, args: [code])
        case let (label?, nil):
            return copy("main.failed.meta.phase_only", mode: mode, args: [label])
        case (nil, nil):
            return nil
        }
    }

    /// What Copy Error puts on the pasteboard: the extension's name, the context
    /// line, the summary and the technical detail, one per line. Nil when there
    /// is nothing to copy.
    static func errorReport(name: String?, meta: String?, summary: String?, detail: String?) -> String? {
        let parts = [name, meta, summary, detail].compactMap { text -> String? in
            guard let text, !text.isEmpty else { return nil }
            return text
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}
