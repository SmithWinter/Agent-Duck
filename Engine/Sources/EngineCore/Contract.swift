import EngineManifest
import Foundation

/// The wire contract between the app and this engine.
///
/// Spec: `docs/specs/engine-contract.md`. Every type here is a transcription of
/// a table in that document; when the two disagree, the document wins and this
/// file is the bug.
public enum Contract {
    /// The highest contract version this engine speaks.
    public static let version = 1

    /// Versions this engine can answer with, newest first. Negotiation picks the
    /// highest entry `<=` what the app asked for.
    public static let supported = [1]
}

// MARK: - Phase

/// Mirrors `ConvertPhase` in the app exactly: same cases, same order, same
/// `rawValue`. The app's progress ring is driven by that enum, so a mismatch
/// here is a contract violation, not a rename.
///
/// `Sources/ConvertPhase.swift:4-5` is the authority.
public enum Phase: Int, Sendable, CaseIterable {
    case idle = 0
    case checking
    case extracting
    case reading
    case staging
    case packaging
    case building
    case installing
    case finishing
    case done
    case failed

    /// The name on the wire. Spelled out rather than derived from the case name
    /// so a future rename of a Swift case cannot silently change the protocol.
    public var wireName: String {
        switch self {
        case .idle: return "idle"
        case .checking: return "checking"
        case .extracting: return "extracting"
        case .reading: return "reading"
        case .staging: return "staging"
        case .packaging: return "packaging"
        case .building: return "building"
        case .installing: return "installing"
        case .finishing: return "finishing"
        case .done: return "done"
        case .failed: return "failed"
        }
    }
}

// MARK: - Payload vocabularies

public enum Severity: String, Sendable {
    case error, warning, info
}

public enum TransformStatus: String, Sendable {
    case applied, skipped, degraded, failed
}

public enum ArtifactKind: String, Sendable {
    case app, appex, report, log
}

/// The five fix ids the app maps to a copy key `failure.fix.<id lowercased>`.
public enum FixID: String, Sendable, CaseIterable {
    case openXcodeSettings = "OPEN_XCODE_SETTINGS"
    case retryOrReport = "RETRY_OR_REPORT"
    case chooseInput = "CHOOSE_INPUT"
    case none = "NONE"
    case reinstallApp = "REINSTALL_APP"
}

/// The 21 error codes. `ENGINE_MISSING` and `ENGINE_PROTOCOL_VIOLATION` are
/// emitted by the app, never by the engine — they live here so the UI has one
/// error path, not two.
public enum ErrorCode: String, Sendable, CaseIterable {
    case buildFailed = "BUILD_FAILED"
    case packagerNoOutput = "PACKAGER_NO_OUTPUT"
    case bundleIDMismatch = "BUNDLE_ID_MISMATCH"
    case inputNotFound = "INPUT_NOT_FOUND"
    case conversionIncomplete = "CONVERSION_INCOMPLETE"
    case inputUnreadable = "INPUT_UNREADABLE"
    case inputUnsupported = "INPUT_UNSUPPORTED"
    case manifestInvalid = "MANIFEST_INVALID"
    case compatBlocking = "COMPAT_BLOCKING"
    /// Raised only when the build itself fails on signing. A `--team` id that no
    /// identity matches is a warning, not this: the run falls back and finishes.
    case signingNoIdentity = "SIGNING_NO_IDENTITY"
    case signingFailed = "SIGNING_FAILED"
    case xcodeNotReady = "XCODE_NOT_READY"
    case installFailed = "INSTALL_FAILED"
    case reportWriteFailed = "REPORT_WRITE_FAILED"
    case parseCheckFailed = "PARSE_CHECK_FAILED"
    case idempotencyFailed = "IDEMPOTENCY_FAILED"
    case transformBudgetExceeded = "TRANSFORM_BUDGET_EXCEEDED"
    case contractVersionUnsupported = "CONTRACT_VERSION_UNSUPPORTED"
    case engineMissing = "ENGINE_MISSING"
    case engineProtocolViolation = "ENGINE_PROTOCOL_VIOLATION"
    case internalError = "INTERNAL"

    /// The suggested fix, from the table in §5.
    public var defaultFix: FixID {
        switch self {
        case .buildFailed, .signingNoIdentity, .signingFailed, .xcodeNotReady:
            return .openXcodeSettings
        case .inputNotFound, .inputUnreadable, .inputUnsupported:
            return .chooseInput
        case .compatBlocking, .reportWriteFailed:
            return .none
        case .contractVersionUnsupported, .engineMissing, .engineProtocolViolation:
            return .reinstallApp
        default:
            return .retryOrReport
        }
    }

    /// The default `blocking` value. Every code in the table is blocking today;
    /// the property exists so a future non-blocking code has somewhere to say so.
    public var defaultBlocking: Bool { true }

    /// The message template from §5. `<...>` marks a value the caller fills in.
    public var defaultMessage: String {
        switch self {
        case .buildFailed: return "xcodebuild exited <code>"
        case .packagerNoOutput: return "the packager produced no appex"
        case .bundleIDMismatch: return "appex bundle id does not match the app"
        case .inputNotFound: return "input not found: <path>"
        case .conversionIncomplete: return "conversion did not complete"
        case .inputUnreadable: return "cannot read the archive"
        case .inputUnsupported: return "not a browser extension"
        case .manifestInvalid: return "manifest.json is not a usable extension manifest"
        case .compatBlocking: return "the extension has blocking errors"
        case .signingNoIdentity: return "no signing identity for team <id>"
        case .signingFailed: return "codesign exited <code>"
        case .xcodeNotReady: return "Xcode is not ready"
        case .installFailed: return "could not install to /Applications"
        case .reportWriteFailed: return "could not write the report"
        case .parseCheckFailed: return "transform broke <file>"
        case .idempotencyFailed: return "transform is not idempotent: <id>"
        case .transformBudgetExceeded: return "transform changed <n> bytes, budget <m>"
        case .contractVersionUnsupported: return "engine speaks contract <a>, app needs <b>"
        case .engineMissing: return "engine missing from the app bundle"
        case .engineProtocolViolation: return "engine broke the contract"
        case .internalError: return "internal engine error"
        }
    }
}

// MARK: - Payloads

public struct Counts: Sendable, Equatable {
    public var transforms: Int
    public var degraded: Int
    public var issues: Int
    public var blockingIssues: Int

    public init(transforms: Int = 0, degraded: Int = 0, issues: Int = 0, blockingIssues: Int = 0) {
        self.transforms = transforms
        self.degraded = degraded
        self.issues = issues
        self.blockingIssues = blockingIssues
    }
}

public struct Issue: Sendable {
    public var severity: Severity
    public var category: String
    public var message: String
    public var file: String?
    public var line: Int?
    public var autoFixed: Bool

    /// Computed, not stored: §3.2 makes the engine the single source of truth for
    /// `blocking`, and the app stops deriving it. Two places computing this is
    /// how they drift.
    public var blocking: Bool { severity == .error && !autoFixed }

    public init(
        severity: Severity,
        category: String,
        message: String,
        file: String? = nil,
        line: Int? = nil,
        autoFixed: Bool = false
    ) {
        self.severity = severity
        self.category = category
        self.message = message
        self.file = file
        self.line = line
        self.autoFixed = autoFixed
    }
}

public struct TransformEvent: Sendable {
    public var id: String
    public var file: String
    public var quirk: String?
    public var status: TransformStatus
    public var reason: String?
    public var before: String?
    public var after: String?
    public var diffBytes: Int
    public var budgetBytes: Int

    public init(
        id: String,
        file: String,
        quirk: String? = nil,
        status: TransformStatus,
        reason: String? = nil,
        before: String? = nil,
        after: String? = nil,
        diffBytes: Int,
        budgetBytes: Int
    ) {
        self.id = id
        self.file = file
        self.quirk = quirk
        self.status = status
        self.reason = reason
        self.before = before
        self.after = after
        self.diffBytes = diffBytes
        self.budgetBytes = budgetBytes
    }
}

public struct Artifact: Sendable {
    public var kind: ArtifactKind
    public var path: String
    public var bundleID: String?
    public var signed: Bool?
    public var adhoc: Bool?

    public init(
        kind: ArtifactKind,
        path: String,
        bundleID: String? = nil,
        signed: Bool? = nil,
        adhoc: Bool? = nil
    ) {
        self.kind = kind
        self.path = path
        self.bundleID = bundleID
        self.signed = signed
        self.adhoc = adhoc
    }
}

public struct Result: Sendable {
    public var appPath: String
    public var bundleID: String?
    public var durationMs: Int
    public var counts: Counts
    public var reportPath: String

    public init(
        appPath: String,
        bundleID: String? = nil,
        durationMs: Int,
        counts: Counts,
        reportPath: String
    ) {
        self.appPath = appPath
        self.bundleID = bundleID
        self.durationMs = durationMs
        self.counts = counts
        self.reportPath = reportPath
    }
}

public struct EngineError: Sendable, Error {
    public var code: ErrorCode
    public var message: String
    public var detail: String?
    public var blocking: Bool
    public var fix: FixID?
    public var phase: Phase?

    public init(
        code: ErrorCode,
        message: String? = nil,
        detail: String? = nil,
        blocking: Bool? = nil,
        fix: FixID? = nil,
        phase: Phase? = nil
    ) {
        self.code = code
        self.message = message ?? code.defaultMessage
        self.detail = detail
        self.blocking = blocking ?? code.defaultBlocking
        self.fix = fix ?? code.defaultFix
        self.phase = phase
    }
}

// MARK: - Event

/// The six event types. Nothing else goes on stdout.
public enum Event: Sendable {
    case phase(Phase, detail: String? = nil)
    case issue(Issue)
    case transform(TransformEvent)
    case artifact(Artifact)
    case result(Result)
    case error(EngineError)

    public var typeName: String {
        switch self {
        case .phase: return "phase"
        case .issue: return "issue"
        case .transform: return "transform"
        case .artifact: return "artifact"
        case .result: return "result"
        case .error: return "error"
        }
    }

    /// The envelope `phase` field. For a `phase` event it is the payload; for an
    /// `error` it is where the failure happened; for the rest it is the phase the
    /// engine was in when it emitted.
    public var phase: Phase? {
        switch self {
        case .phase(let phase, _): return phase
        case .error(let error): return error.phase
        case .issue, .transform, .artifact, .result: return nil
        }
    }

    /// Serialises the envelope plus payload. `phase` is written once, right after
    /// `type`, so the field order matches the examples in §3.
    ///
    /// `current` is the phase the engine is in, used as the envelope value for
    /// events that carry no phase of their own. An event that names a phase —
    /// `phase` itself, or an `error` that says where it happened — wins over it.
    public func json(version: Int, seq: Int, current: Phase? = nil) -> JSONValue {
        var object = JSONObject()
        object.field("v", version)
        object.field("seq", seq)
        object.field("type", typeName)
        object.field("phase", (self.phase ?? current)?.wireName)

        switch self {
        case .phase(_, let detail):
            object.field("detail", detail)

        case .issue(let issue):
            object.field("severity", issue.severity.rawValue)
            object.field("category", issue.category)
            object.field("message", issue.message)
            object.field("file", issue.file)
            object.field("line", issue.line)
            object.field("autoFixed", issue.autoFixed)
            object.field("blocking", issue.blocking)

        case .transform(let transform):
            object.field("id", transform.id)
            object.field("file", transform.file)
            object.field("quirk", transform.quirk)
            object.field("status", transform.status.rawValue)
            object.field("reason", transform.reason)
            object.field("before", transform.before)
            object.field("after", transform.after)
            object.field("diffBytes", transform.diffBytes)
            object.field("budgetBytes", transform.budgetBytes)

        case .artifact(let artifact):
            object.field("kind", artifact.kind.rawValue)
            object.field("path", artifact.path)
            object.field("bundleID", artifact.bundleID)
            object.field("signed", artifact.signed)
            object.field("adhoc", artifact.adhoc)

        case .result(let result):
            object.field("ok", true)
            object.field("appPath", result.appPath)
            object.field("bundleID", result.bundleID)
            object.field("durationMs", result.durationMs)
            var counts = JSONObject()
            counts.field("transforms", result.counts.transforms)
            counts.field("degraded", result.counts.degraded)
            counts.field("issues", result.counts.issues)
            counts.field("blockingIssues", result.counts.blockingIssues)
            object.field("counts", counts.value)
            object.field("reportPath", result.reportPath)

        case .error(let error):
            object.field("code", error.code.rawValue)
            object.field("message", error.message)
            object.field("detail", error.detail)
            object.field("blocking", error.blocking)
            object.field("fix", error.fix?.rawValue)
        }

        return object.value
    }
}
