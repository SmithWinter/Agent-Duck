import Foundation

/// `manifest.json` reading and rewriting.
///
/// Spec: `docs/architecture/pipeline.md`, stage `parse`.
///
/// Phase A ships the one fact the error table depends on: an input without this
/// file at its root is not a browser extension, and that is `INPUT_UNSUPPORTED`
/// rather than `MANIFEST_INVALID`.
public enum Manifest {
    public static let fileName = "manifest.json"
}
