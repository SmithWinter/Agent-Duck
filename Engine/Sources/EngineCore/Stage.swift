import Foundation

/// The eight stages of a conversion, in order.
///
/// Spec: `docs/architecture/pipeline.md`. A stage owns zero or more phases; the
/// phases it owns are the only ones it may emit, and the concatenation over all
/// stages must equal the app's `ConvertPhase.track` exactly.
public enum Stage: String, Sendable, CaseIterable {
    case ingest
    case parse
    case model
    case plan
    case transform
    case emit
    case verify
    case report

    /// The phases this stage emits, in order. Empty for stages that do work
    /// without moving the progress ring — the app has no phase for "build the
    /// model", and inventing one would change `ConvertPhase`.
    public var phases: [Phase] {
        switch self {
        case .ingest: return [.extracting]
        case .parse: return [.reading]
        case .model: return []
        case .plan: return [.staging]
        case .transform: return []
        case .emit: return [.packaging, .building, .installing]
        case .verify: return []
        case .report: return []
        }
    }

    /// Every phase the engine may emit, in wire order. This is the value the
    /// contract's §4 table describes, and a test asserts it.
    public static var phaseTrack: [Phase] {
        allCases.flatMap(\.phases)
    }
}
