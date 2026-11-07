import Foundation

/// High-level phases the user-mode UI animates through, derived by parsing CLI output.
enum ConvertPhase: Int, CaseIterable, Identifiable {
    case idle, checking, extracting, reading, staging, packaging, building, installing, finishing, done, failed

    var id: Int { rawValue }

    /// Phases that make up the running progress track (excludes idle/done/failed).
    static var track: [ConvertPhase] { [.extracting, .reading, .staging, .packaging, .building, .installing] }

    /// True while the progress bar is racing the last stretch to 100% after the
    /// CLI has already exited successfully.
    var isFinishing: Bool { self == .finishing }

    /// Mode-aware copy, read from the active mode (see `copy(_:mode:)`).
    @MainActor
    var title: String {
        switch self {
        case .idle:       return T("progress.phase.idle.title")
        case .checking:   return T("progress.phase.checking.title")
        case .extracting: return T("progress.phase.extracting.title")
        case .reading:    return T("progress.phase.reading.title")
        case .staging:    return T("progress.phase.staging.title")
        case .packaging:  return T("progress.phase.packaging.title")
        case .building:   return T("progress.phase.building.title")
        case .installing: return T("progress.phase.installing.title")
        case .finishing:  return T("progress.phase.finishing.title")
        case .done:       return T("main.delivered.title")
        case .failed:     return T("main.failed.title")
        }
    }

    @MainActor
    var subtitle: String {
        switch self {
        case .idle:       return ""
        case .checking:   return T("progress.phase.checking.subtitle")
        case .extracting: return T("progress.phase.extracting.subtitle")
        case .reading:    return T("progress.phase.reading.subtitle")
        case .staging:    return T("progress.phase.staging.subtitle")
        case .packaging:  return T("progress.phase.packaging.subtitle")
        case .building:   return T("progress.phase.building.subtitle")
        case .installing: return T("progress.phase.installing.subtitle")
        case .finishing:  return T("progress.phase.finishing.subtitle")
        case .done:       return T("main.delivered.subtitle")
        case .failed:     return T("main.failed.subtitle")
        }
    }

    /// Fractional progress for the ring (0…1).
    var fraction: Double {
        switch self {
        case .idle:      return 0
        case .finishing: return 1
        case .done:      return 1
        case .failed:    return 1
        default:
            guard let idx = ConvertPhase.track.firstIndex(of: self) else { return 0 }
            return Double(idx + 1) / Double(ConvertPhase.track.count + 1)
        }
    }

    /// Detect a phase from a stripped CLI output line. nil = no transition.
    static func detect(from line: String) -> ConvertPhase? {
        if line.contains("Extracting ") { return .extracting }
        if line.contains("Loaded \"") { return .reading }
        if line.contains("Staging clean") { return .staging }
        if line.contains("safari-web-extension-packager") { return .packaging }
        if line.contains("Building (") { return .building }
        if line.contains("Installed →") || line.contains("Installed:") { return .installing }
        return nil
    }
}
