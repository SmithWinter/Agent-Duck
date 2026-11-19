import Foundation

/// A real JavaScript tokenizer, so a transform can tell a call from a string
/// literal that happens to contain the same text.
///
/// Spec: `docs/architecture/transform-registry.md`.
///
/// Phase A ships no tokenizer. The design rejects regex for this job, and a
/// half-written tokenizer that silently mis-tokenises is worse than none: it
/// would make the parse-check post-condition pass on broken output.
public enum JSTokenizer {
    public static let implemented = false
}
