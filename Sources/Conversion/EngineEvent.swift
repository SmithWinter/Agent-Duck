import Foundation

/// One event on the engine's stdout, as `docs/specs/engine-contract.md` §3 types
/// it. The six cases are the six `type` values on the wire; there are no others.
enum EngineEvent: Equatable {
    /// The run moved to this phase. `detail` is the engine's own words for the
    /// step, meant for the log and never parsed.
    case phase(ConvertPhase, detail: String?)
    /// A finding about the extension. Carries the engine's own `blocking` verdict.
    case issue(Issue)
    /// One source change, applied or not. `degraded` means a feature was lost.
    case transform(Transform)
    /// A file the engine produced. `kind: .app` is the installed app.
    case artifact(Artifact)
    /// The end of a successful session.
    case result(Outcome)
    /// The engine's reason for ending a session in failure.
    case failure(Failure)

    /// A finding about the extension, blocking or not (contract §3.2).
    struct Issue: Equatable {
        let severity: String
        let category: String
        let message: String
        let file: String?
        let line: Int?
        let autoFixed: Bool
        let blocking: Bool
    }

    /// One change the engine made to source (contract §3.3).
    struct Transform: Equatable {
        let id: String
        let file: String
        let quirk: String?
        let status: String
        let reason: String?
        let diffBytes: Int
        let budgetBytes: Int
    }

    /// A file the engine produced (contract §3.4). An unknown `kind` from a newer
    /// engine decodes to nothing, which is how this build tolerates a new value.
    struct Artifact: Equatable {
        enum Kind: String, Equatable {
            case app, appex, report, log
        }
        let kind: Kind
        let path: String
        let bundleID: String?
        let signed: Bool?
        let adhoc: Bool?
    }

    /// The counts a `result` reports, so the caller can check them against the
    /// events it actually received (contract §3.5).
    struct Outcome: Equatable {
        struct Counts: Decodable, Equatable {
            let transforms: Int
            let degraded: Int
            let issues: Int
            let blockingIssues: Int
        }
        let appPath: String
        let bundleID: String?
        let durationMs: Int
        let counts: Counts
        let reportPath: String
    }

    /// A session-ending failure, or one the engine recovered from (contract §3.6).
    /// `detail` is the engine's specific reason — which file, which limit — and
    /// is what turns a generic "cannot read the archive" into a diagnosis.
    struct Failure: Equatable {
        let code: String
        let message: String
        let detail: String?
        let fix: String?
        let blocking: Bool
    }
}

/// The envelope every contract line carries (contract §2): version, sequence and
/// type. The pipeline decodes these three to run the session-level checks (one `v`
/// per session, `seq` consecutive from 1) without caring which payload the line
/// has — a check that must not depend on the event vocabulary staying six types.
struct EngineEnvelope: Decodable, Sendable {
    let v: Int
    let seq: Int
    let type: String

    /// Decodes one stdout line's envelope. Nil when the line is not a JSON object
    /// with `v`, `seq` and `type` — prose, or JSON the contract does not allow on
    /// stdout in `--contract-version` mode.
    static func parse(_ line: String) -> EngineEnvelope? {
        guard let data = line.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(EngineEnvelope.self, from: data)
    }
}

extension EngineEvent {
    /// Decodes one line of the engine's stdout. `nil` means the line carries no
    /// event: prose from the pre-contract engine, a stderr line arriving on the
    /// same callback, or a `type` this build does not know. Ignoring the unknown is
    /// deliberate — it is what lets an engine add fields and event types without
    /// breaking this app (contract §7).
    static func decode(_ line: String) -> EngineEvent? {
        guard let data = line.data(using: .utf8),
              let event = try? JSONDecoder().decode(Envelope.self, from: data) else { return nil }
        switch event.type {
        case "phase":
            guard let name = event.phase, let phase = phase(named: name) else { return nil }
            return .phase(phase, detail: event.detail)
        case "issue":
            guard let severity = event.severity,
                  let category = event.category,
                  let message = event.message,
                  let autoFixed = event.autoFixed,
                  let blocking = event.blocking else { return nil }
            return .issue(Issue(severity: severity,
                                category: category,
                                message: message,
                                file: event.file,
                                line: event.line,
                                autoFixed: autoFixed,
                                blocking: blocking))
        case "transform":
            guard let id = event.id,
                  let file = event.file,
                  let status = event.status,
                  let diffBytes = event.diffBytes,
                  let budgetBytes = event.budgetBytes else { return nil }
            return .transform(Transform(id: id,
                                        file: file,
                                        quirk: event.quirk,
                                        status: status,
                                        reason: event.reason,
                                        diffBytes: diffBytes,
                                        budgetBytes: budgetBytes))
        case "artifact":
            guard let kind = event.kind.flatMap(Artifact.Kind.init(rawValue:)),
                  let path = event.path else { return nil }
            return .artifact(Artifact(kind: kind,
                                      path: path,
                                      bundleID: event.bundleID,
                                      signed: event.signed,
                                      adhoc: event.adhoc))
        case "result":
            guard let appPath = event.appPath,
                  let durationMs = event.durationMs,
                  let counts = event.counts,
                  let reportPath = event.reportPath else { return nil }
            return .result(Outcome(appPath: appPath,
                                   bundleID: event.bundleID,
                                   durationMs: durationMs,
                                   counts: counts,
                                   reportPath: reportPath))
        case "error":
            guard let code = event.code,
                  let message = event.message,
                  let blocking = event.blocking else { return nil }
            return .failure(Failure(code: code,
                                    message: message,
                                    detail: event.detail,
                                    fix: event.fix,
                                    blocking: blocking))
        default:
            return nil
        }
    }

    /// The phase each wire name stands for. `ConvertPhase` is the UI's vocabulary
    /// and the contract adopts it whole, so this table is the single place the two
    /// names meet.
    static func phase(named name: String) -> ConvertPhase? {
        switch name {
        case "idle": return .idle
        case "checking": return .checking
        case "extracting": return .extracting
        case "reading": return .reading
        case "staging": return .staging
        case "packaging": return .packaging
        case "building": return .building
        case "installing": return .installing
        case "finishing": return .finishing
        case "done": return .done
        case "failed": return .failed
        default: return nil
        }
    }

    /// One stdout line, flattened: every field the six payloads document, all
    /// optional because each event type fills only its own. `JSONDecoder` ignores
    /// the rest of the line, including the `v` and `seq` envelope (§2), which the
    /// session-level protocol check reads rather than a single line.
    private struct Envelope: Decodable {
        let type: String
        let phase: String?
        let detail: String?
        let severity: String?
        let category: String?
        let message: String?
        let file: String?
        let line: Int?
        let autoFixed: Bool?
        let blocking: Bool?
        let id: String?
        let quirk: String?
        let status: String?
        let reason: String?
        let diffBytes: Int?
        let budgetBytes: Int?
        let kind: String?
        let path: String?
        let bundleID: String?
        let signed: Bool?
        let adhoc: Bool?
        let appPath: String?
        let durationMs: Int?
        let counts: Outcome.Counts?
        let reportPath: String?
        let code: String?
        let fix: String?
    }
}
