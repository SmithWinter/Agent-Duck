import Foundation

/// What the user picked under Settings → Signing, and which team a conversion
/// therefore signs with.
///
/// The pick is one stored string (`@AppStorage("signingSelection")`) rather than
/// an index or a struct, so a team id costs no more to persist than the two
/// named choices, and a list that changes under the selection — a team removed
/// from Xcode, or a Mac that never had it — still leaves a value the resolver
/// can read.
enum SigningSelection: Equatable {
    /// Sign with the best team this Mac has: a paid membership ahead of a
    /// personal team.
    case auto
    /// Sign ad-hoc. Safari disables an ad-hoc extension on every quit, so this
    /// is the user knowingly taking an extension that only lives until then.
    case adhoc
    /// Sign with this team id, if this Mac can still sign with it.
    case team(String)

    /// The two named choices. The UI writes these strings, and reads them back
    /// as a selection, so the literals live here rather than in each caller.
    static let autoRaw = "auto"
    static let adhocRaw = "adhoc"

    /// A stored string as a selection. Empty is "auto": an untouched or reset
    /// key means the user has not chosen, which is what auto is.
    init(raw: String) {
        let raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch raw {
        case "", Self.autoRaw: self = .auto
        case Self.adhocRaw: self = .adhoc
        // Everything else is read as a team id. Its shape is not checked here:
        // whether this Mac can still sign with it is what `teamArgument` asks,
        // and a wrong answer to that is the same as "auto".
        default: self = .team(raw)
        }
    }

    /// The `--team` value the selection resolves to, or nil when the engine
    /// should detect a team itself.
    ///
    /// A named team is taken at its word even when it does not lead `teams`: the
    /// user picked it, and leading the list means "best", not "wanted". Auto
    /// resolves to the best team explicitly rather than to nil, so the id handed
    /// to the engine is the one the app is showing; nil is left for a Mac with
    /// no signable team, where "auto" is the engine's own detection and its
    /// ad-hoc fallback. Both cases end up ad-hoc, but only nil says so from the
    /// engine's side.
    ///
    /// Pure, so the cases worth asserting — a stale id, an id chosen among
    /// several teams, ad-hoc against an empty list — need no keychain.
    static func teamArgument(selection: String, teams: [SigningAccount.Team]) -> String? {
        switch SigningSelection(raw: selection) {
        case .adhoc:
            return adhocRaw
        case .team(let id) where teams.contains { $0.id == id }:
            return id
        // "auto", and an id no team answers to. Both sign with the best team
        // there is; with none, nil lets the engine detect one.
        case .auto, .team:
            return SigningAccount.signingTeam(from: teams)?.id
        }
    }
}
