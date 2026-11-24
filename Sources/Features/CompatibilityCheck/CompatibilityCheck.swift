import Foundation

/// One error the CLI refuses to convert over, as its analyzer reports it.
struct BlockingError: Equatable {
    let category: String
    let message: String

    /// A content blocker built on blocking `webRequest`. The CLI refuses it,
    /// but it isn't broken: it installs and its element hiding still runs,
    /// only the request blocking does nothing. So it gets converted and gets
    /// no warning.
    var isContentBlocker: Bool { category == "content-blocker" }
}

/// The one thing the CLI's analyzer can say for certain: this extension won't
/// work in Safari. Warnings are left out on purpose. They're pattern matches
/// that can't tell a broken feature from a harmless one, and a list of them
/// reads as "this won't work" to someone deciding whether to convert it.
struct CompatibilityVerdict: Equatable {
    /// The analyzer's own wording. Too technical for the card; it goes into the
    /// issue report so a wrong verdict can be checked.
    let details: [String]

    /// The analyzer's categories for the blocking errors, e.g. `["icons", "api"]`.
    /// The stats keep these and not `details`, because a message names a file
    /// inside the extension while a category is a fixed word.
    let categories: [String]

    var title: String { String(localized: "This extension won't work in Safari") }
    var message: String {
        String(localized: "It has mistakes Safari won't accept, like a missing file. They're in the extension itself, so converting can't fix them.")
    }

    /// Nil unless something other than the content-blocker case is in there.
    init?(blockingErrors: [BlockingError]) {
        let broken = blockingErrors.filter { !$0.isContentBlocker }
        guard !broken.isEmpty else { return nil }
        details = broken.map(\.message)
        categories = broken.map(\.category)
    }
}

enum CompatibilityCheck {
    /// Always nil, on purpose. The pre-flight check ran the node engine's
    /// `--analyze`; the node engine is no longer in the bundle, and the native
    /// engine has no analyzer yet, so there is nothing to ask. The call is kept —
    /// and answers "no verdict" rather than being deleted — so the caller needs no
    /// branch and the day the engine grows an analyzer there is one place to fill
    /// in. A refusal still reaches the user through the run's own output
    /// (`verdict(fromLog:)`). `path` stays in the signature for the caller that
    /// hands over the input it just picked.
    static func run(path: String) async -> CompatibilityVerdict? {
        nil
    }

    /// Read the `issues` array out of a report (`docs/specs/report-format.md`): the
    /// engine leaves the exit code to say nothing the report doesn't, so a report
    /// full of blocking errors and a clean one arrive with the same status.
    static func verdict(fromReport data: Data) -> CompatibilityVerdict? {
        struct Report: Decodable {
            struct Issue: Decodable {
                let severity: String
                let category: String
                let message: String
                let autoFixed: Bool?
            }
            let issues: [Issue]
        }
        guard let report = try? JSONDecoder().decode(Report.self, from: data) else { return nil }
        let blocking = report.issues
            .filter { $0.severity == "error" && $0.autoFixed != true }
            .map { BlockingError(category: $0.category, message: $0.message) }
        return CompatibilityVerdict(blockingErrors: blocking)
    }

    /// The same verdict, read back from a conversion's log when the CLI refused
    /// to convert. Covers runs that start before the check could finish: store
    /// installs, batches, a quick click on Convert.
    static func verdict(fromLog lines: [String]) -> CompatibilityVerdict? {
        refusal(inLog: lines).flatMap(CompatibilityVerdict.init(blockingErrors:))
    }

    /// The errors the latest run in `lines` was refused over, or nil when it
    /// wasn't refused. Needs the CLI's refusal line, not just an ERROR block:
    /// that block can hold auto-fixed errors that didn't stop anything.
    static func refusal(inLog lines: [String]) -> [BlockingError]? {
        let start = lines.lastIndex { $0.hasPrefix("$ viaduct") }.map { $0 + 1 } ?? 0
        let run = lines[start...]
        guard run.contains(where: { $0.contains("blocking error(s)") }) else { return nil }

        var blocking: [BlockingError] = []
        var inErrors = false
        var pending: String?    // category of a bullet whose message is the next line
        for line in run {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let category = pending {
                blocking.append(BlockingError(category: category, message: trimmed))
                pending = nil
                continue
            }
            if !line.hasPrefix(" ") {
                inErrors = trimmed.hasPrefix("ERROR (")
                continue
            }
            // "  • [icons] manifest.json", "  • [api] a.js:3 [auto-fixed]"
            guard inErrors, trimmed.hasPrefix("• ["), !trimmed.contains("[auto-fixed]"),
                  let close = trimmed.firstIndex(of: "]") else { continue }
            pending = String(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 3)..<close])
        }
        return blocking
    }
}
