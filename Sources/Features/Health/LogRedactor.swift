import Foundation

/// Strips absolute paths out of a log before it goes into a report.
///
/// The engine's own command line starts with the input path, and that path is
/// usually `/Users/<name>/…` — the account name, and whatever folder the user
/// keeps their extensions in. A report is handed to someone else, so every path
/// becomes `<path>` and the rest of the line is left alone: the flags and the
/// team id are what the report is actually for.
enum LogRedactor {
    /// How many lines the report carries. A failure is at the end of the run, and
    /// the whole log can be thousands of lines.
    static let defaultLimit = 200

    /// A quoted path, spaces and all. Runs first: the bare rule below stops at the
    /// first space, which would leave the quotes and the tail of the path behind.
    private static let quotedPath = try! NSRegularExpression(pattern: #""(?:~/|/)[^"\n]*""#)

    /// A bare path: everything from `/` or `~/` up to the next flag or the end of
    /// the line. It runs to a flag rather than to the first space because the
    /// engine's command line is built by joining arguments with spaces, so a path
    /// with a space in it arrives unquoted — `$ viaduct /Users/a/Dark Reader.crx
    /// --install` — and stopping at the space would leave `Reader.crx` behind.
    ///
    /// The cost is that a line with a path and no flag after it loses its tail:
    /// `error: /Users/a/b.crx not found` becomes `error: <path>`. That is the
    /// trade this rule makes on purpose — a missing word in a report is cheaper
    /// than the account name in it.
    ///
    /// The lookbehind keeps `https://…` and `a/b` out of it: a slash after `:`,
    /// another slash or a word character belongs to something else. `--flag=/p`
    /// and a path at the start of a line still match.
    private static let barePath = try! NSRegularExpression(pattern: #"(?<![:/\w])(?:~/|/)[^\n]*?(?=\s-|\n|$)"#)

    /// The last `limit` lines, joined, with every absolute path replaced by
    /// `<path>`. Empty input gives an empty string.
    static func text(from lines: [String], limit: Int = defaultLimit) -> String {
        let joined = lines.suffix(max(0, limit)).joined(separator: "\n")
        guard !joined.isEmpty else { return "" }
        return redact(joined)
    }

    /// Quoted paths first, then bare ones, so the bare rule never sees the inside
    /// of a quoted path and leaves a stray quote behind.
    private static func redact(_ text: String) -> String {
        var result = text
        for regex in [quotedPath, barePath] {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "<path>")
        }
        return result
    }
}
