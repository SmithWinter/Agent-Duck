import Foundation

/// High-level phases the user-mode UI animates through, derived by parsing CLI output.
enum ConvertPhase: Int, CaseIterable, Identifiable {
    case idle, extracting, reading, staging, packaging, building, installing, finishing, done, failed

    var id: Int { rawValue }

    /// Phases that make up the running progress track (excludes idle/done/failed).
    static var track: [ConvertPhase] { [.extracting, .reading, .staging, .packaging, .building, .installing] }

    /// True while the progress bar is racing the last stretch to 100% after the
    /// CLI has already exited successfully.
    var isFinishing: Bool { self == .finishing }

    var title: String {
        switch self {
        case .idle:       return String(localized: "Ready to roll")
        case .extracting: return String(localized: "Unpacking the goods")
        case .reading:    return String(localized: "Reading the manifest")
        case .staging:    return String(localized: "Repacking for the border")
        case .packaging:  return String(localized: "Preparing Safari papers")
        case .building:   return String(localized: "Building and stamping the papers")
        case .installing: return String(localized: "Crossing into Safari")
        case .finishing:  return String(localized: "Covering our tracks")
        case .done:       return String(localized: "Delivered")
        case .failed:     return String(localized: "That run didn't make it")
        }
    }

    var subtitle: String {
        switch self {
        case .idle:       return ""
        case .extracting: return String(localized: "Cracking open the crate")
        case .reading:    return String(localized: "Checking what Safari customs let through")
        case .staging:    return String(localized: "Swapping Chromium parts for Safari ones")
        case .packaging:  return String(localized: "Building the Xcode project")
        case .building:   return String(localized: "This is the slow part. A minute or two is normal.")
        case .installing: return String(localized: "Checking in with Safari")
        case .finishing:  return String(localized: "Almost across the border")
        case .done:       return String(localized: "Turn it on in Safari → Settings → Extensions")
        case .failed:     return String(localized: "Copy the log to see where it went wrong.")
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
