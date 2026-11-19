import Foundation

/// Strips what identifies the person using the Mac out of a log before it goes
/// into a report.
///
/// The engine's own command line starts with the input path, and that path is
/// usually `/Users/<name>/…` — the account name, and whatever folder the user
/// keeps their extensions in. A report is handed to someone else, so every path
/// becomes `<path>`, the account's own name becomes `<user>`, and the name inside
/// a signing identity becomes `<name>`. The rest of the line is left alone: the
/// flags and the team id are what the report is actually for.
enum LogRedactor {
    /// A quoted path, spaces and all. Runs first: the bare rule below stops at the
    /// first space, which would leave the quotes and the tail of the path behind.
    private static let quotedPath = try! NSRegularExpression(pattern: #""(?:~/|/)[^"\n]*""#)

    /// A bare path: everything from `/` or `~/` up to the next flag or the end of
    /// the line. It runs to a flag rather than to the first space because the
    /// engine's command line is built by joining arguments with spaces, so a path
    /// with a space in it arrives unquoted — `$ viaduct /Users/a/Dark Reader.crx
    /// --install` — and stopping at the space would leave `Reader.crx` behind.
    ///
    /// A flag is a dash or two followed by a letter, so a folder named `My - Folder`
    /// keeps its tail: ` - ` is a dash with a space after it, not a flag. The cost
    /// is that a line with a path and no flag after it loses its tail: `error:
    /// /Users/a/b.crx not found` becomes `error: <path>`. That is the trade this
    /// rule makes on purpose — a missing word in a report is cheaper than the
    /// account name in it.
    ///
    /// The lookbehind keeps `https://…` and `a/b` out of it: a slash after `:`,
    /// another slash or a word character belongs to something else. `--flag=/p`
    /// and a path at the start of a line still match.
    private static let barePath = try! NSRegularExpression(pattern: #"(?<![:/\w])(?:~/|/)[^\n]*?(?=\s-{1,2}[A-Za-z]|\n|$)"#)

    /// A `file://` URL. It runs before the bare-path rule because that rule's
    /// lookbehind refuses a slash after a colon or another slash, and `file:///`
    /// has three in a row — so every path in a file URL used to go through whole.
    /// The scheme is captured so the replacement keeps it: a reader can still tell
    /// a file URL from a bare path.
    private static let fileURL = try! NSRegularExpression(pattern: #"(file://)[^\s"']*"#)

    /// The name inside a signing identity: `Apple Development: Jane Doe
    /// (ABCDE12345)` becomes `Apple Development: <name> (ABCDE12345)`. The team id
    /// stays, because it is what a signing failure is read for; the person's name
    /// does not belong in a file handed to someone else.
    private static let signingName = try! NSRegularExpression(
        pattern: #"((?:Apple Development|Apple Distribution|Developer ID (?:Application|Installer)|Mac Developer|iPhone Developer): )[^\n(]+\(([A-Z0-9]{10})\)"#)

    /// A name shorter than this is too short to identify anyone on its own, and
    /// replacing every `a` in the log would shred the report it is meant to explain.
    private static let minimumNameLength = 3

    /// The names that identify the person using the Mac: the account's short name,
    /// the home folder's name, and the full name from the address book, whole and
    /// split into its parts.
    static var accountNames: [String] {
        var names = [NSUserName()]
        let home = FileManager.default.homeDirectoryForCurrentUser.lastPathComponent
        if !home.isEmpty { names.append(home) }
        let full = NSFullUserName()
        if !full.isEmpty {
            names.append(full)
            names.append(contentsOf: full.split(separator: " ").map(String.init))
        }
        return names
    }

    /// The Mac's own name, which macOS defaults to `<Full Name>-MacBook-Pro.local`
    /// and so usually carries the person's name. Both forms are listed: a log line
    /// may carry either.
    static var hostNames: [String] {
        var names: [String] = []
        if let local = Host.current().localizedName, !local.isEmpty { names.append(local) }
        let host = ProcessInfo.processInfo.hostName
        if !host.isEmpty {
            names.append(host)
            if host.hasSuffix(".local") { names.append(String(host.dropLast(6))) }
        }
        return names
    }

    /// Every line, joined, with the identifying parts replaced. Empty input gives
    /// an empty string.
    static func text(from lines: [String], names: [String] = accountNames,
                     hosts: [String] = hostNames) -> String {
        let joined = lines.joined(separator: "\n")
        guard !joined.isEmpty else { return "" }
        return redact(joined, names: names, hosts: hosts)
    }

    /// One string with the identifying parts replaced. The subject line of a report
    /// goes through here too, because a failure summary can carry a path.
    ///
    /// Paths run first, so the account name inside one is already gone by the time
    /// the name rule looks for it. The host name runs before the name rule for the
    /// same reason: the name inside it would otherwise be cut into pieces and the
    /// host name itself would no longer match.
    static func redact(_ text: String, names: [String] = accountNames,
                       hosts: [String] = hostNames) -> String {
        var result = text
        let fileRange = NSRange(result.startIndex..., in: result)
        result = fileURL.stringByReplacingMatches(in: result, range: fileRange,
                                                  withTemplate: "$1<path>")
        for regex in [quotedPath, barePath] {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "<path>")
        }

        // A host name that is exactly the account name is the account name: the
        // name rule below covers it, and `<user>` says more than `<host>` would.
        for host in hosts where host.count >= minimumNameLength && !names.contains(host) {
            result = replacingWholeWord(host, in: result, with: "<host>")
        }

        let identityRange = NSRange(result.startIndex..., in: result)
        result = signingName.stringByReplacingMatches(in: result, range: identityRange,
                                                      withTemplate: "$1<name> ($2)")

        for name in names where name.count >= minimumNameLength {
            result = replacingWholeWord(name, in: result, with: "<user>")
        }
        return result
    }

    /// Replaces one name wherever it stands as a whole word. A name that is part of
    /// a longer word is left alone, so an account called `duc` does not eat `Duck`.
    private static func replacingWholeWord(_ name: String, in text: String,
                                           with replacement: String = "<user>") -> String {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        guard let regex = try? NSRegularExpression(pattern: "\\b\(escaped)\\b", options: [.caseInsensitive]) else {
            return text
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }
}
