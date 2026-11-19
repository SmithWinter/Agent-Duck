import Foundation

/// Zip and CRX extraction, with the app's declared limits.
///
/// Spec: `docs/architecture/pipeline.md`, stage `ingest`.
///
/// Phase A ships the limits only. The extractor itself is Phase B work; the
/// numbers below are copied from the app so the two cannot drift while the
/// engine is being written.
public enum Archive {
    /// Mirrors `SafeUnzip.Limits.standard` (`Sources/Core/SafeUnzip.swift:22`).
    public static let maxEntries = 20_000
    public static let maxUncompressedBytes = 500 * 1024 * 1024

    /// The archive check runs before the first byte is written to disk, not
    /// after — a zip bomb that is only detected during extraction has already
    /// filled the volume.
    public static let checksBeforeExtracting = true
}
