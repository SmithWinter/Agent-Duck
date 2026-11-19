import EngineArchive
import Foundation

/// Runs the stages in order.
///
/// `ingest` is implemented; the rest are not. The pipeline emits a phase only
/// when it actually reaches that stage, so a run that stops at `parse` never
/// claims to have packaged or installed anything.
public struct Pipeline {
    private let emitter: Emitter
    private let workspace: URL

    public init(emitter: Emitter, workspace: URL) {
        self.emitter = emitter
        self.workspace = workspace
    }

    public func run(input: String) throws {
        let extensionRoot = workspace.appendingPathComponent("extension", isDirectory: true)

        // Stage 1 — ingest.
        emitter.emit(.phase(.extracting, detail: (input as NSString).lastPathComponent))
        do {
            try Archive.extract(at: input, to: extensionRoot.path)
        } catch let error as ArchiveError {
            throw Pipeline.failure(for: error, input: input)
        }

        // Stage 2 — parse. Not implemented yet.
        emitter.emit(.phase(.reading))
        throw EngineError(
            code: .internalError,
            message: "stage parse is not implemented",
            detail: "the archive was extracted to \(extensionRoot.path)",
            phase: .reading
        )
    }

    /// Maps an archive failure onto the contract's error table.
    ///
    /// A missing file and an unreadable one are different problems for the user:
    /// one is "pick another file", the other is "this file is broken". The limits
    /// share `INPUT_UNREADABLE` because the contract has no code for "refused for
    /// size", and the numbers go in `detail` so the report still says why.
    static func failure(for error: ArchiveError, input: String) -> EngineError {
        switch error {
        case .notAnArchive, .truncated, .corrupt, .checksumMismatch,
             .unsupportedCompression, .unsupportedZip64, .unsupportedCrxVersion:
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): \(error)",
                phase: .extracting
            )
        case .tooManyEntries(let limit, let found):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): \(found) entries, limit \(limit)",
                phase: .extracting
            )
        case .tooLarge(let limit, let found):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): \(found) bytes uncompressed, limit \(limit)",
                phase: .extracting
            )
        case .unsafePath(let path):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): unsafe path in archive: \(path)",
                phase: .extracting
            )
        case .symlink(let path):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): archive contains a symlink: \(path)",
                phase: .extracting
            )
        }
    }
}
