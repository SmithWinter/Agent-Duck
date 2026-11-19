import XCTest
@testable import Vibeduck

/// Covers the log a report carries: the redaction that keeps the account name and
/// the person's name out of a file handed to someone else, and the flags and team
/// id that have to survive it — they are what the report is read for.
final class LogRedactorTests: XCTestCase {
    // MARK: - Redaction

    /// The engine's own command line starts with the input path, so this is the
    /// line every report carries.
    func testLogLineKeepsTheFlagsAndDropsThePath() {
        let text = LogRedactor.text(from: ["$ viaduct /Users/a/Downloads/x.crx --install --team ABC"])

        XCTAssertTrue(text.contains("<path>"), text)
        XCTAssertFalse(text.contains("/Users/"), text)
        XCTAssertTrue(text.contains("--install"), text)
        XCTAssertTrue(text.contains("--team ABC"), text)
    }

    func testHomeRelativePathIsReplaced() {
        XCTAssertEqual(LogRedactor.text(from: ["~/Downloads/x.crx"]), "<path>")
    }

    /// A path glued to a flag is still a path, and the flag has to stay readable.
    func testPathAfterAnEqualsSignIsReplaced() {
        XCTAssertEqual(LogRedactor.text(from: ["--flag=/some/path"]), "--flag=<path>")
    }

    /// The report links to the releases repository, so its URL must come through
    /// untouched — the slashes in it are not a path.
    func testURLSurvivesUnchanged() {
        let line = "https://github.com/SmithWinter/Vibeduck-releases"

        XCTAssertEqual(LogRedactor.text(from: [line]), line)
    }

    func testTeamIdSurvivesUnchanged() {
        XCTAssertEqual(LogRedactor.text(from: ["--team ABC123"]), "--team ABC123")
    }

    /// A path with a space in it is quoted by the shell, and the quotes go with it.
    func testQuotedPathWithASpaceIsReplaced() {
        XCTAssertEqual(LogRedactor.text(from: [#""/Users/a b/x.crx""#]), "<path>")
    }

    /// The engine's command line is built by joining arguments with spaces, so a
    /// path with a space in it reaches the log unquoted. Stopping at the first
    /// space would leave `Reader.crx` behind.
    func testUnquotedPathWithASpaceIsReplaced() {
        let text = LogRedactor.text(from: ["$ viaduct /Users/a/Dark Reader.crx --install --team ABC"])

        XCTAssertTrue(text.contains("<path>"), text)
        XCTAssertFalse(text.contains("Reader.crx"), text)
        XCTAssertFalse(text.contains("/Users/"), text)
        XCTAssertTrue(text.contains("--install"), text)
        XCTAssertTrue(text.contains("--team ABC"), text)
    }

    /// A folder name can hold ` - `, and the path has to keep going through it: a
    /// dash with a space after it is not a flag, so the tail of the folder name
    /// must not survive on its own.
    func testFolderNameWithADashKeepsTheWholePath() {
        let text = LogRedactor.text(from: ["$ viaduct /Users/a/My - Folder/x.crx --install"])

        XCTAssertEqual(text, "$ viaduct <path> --install")
        XCTAssertFalse(text.contains("Folder"), text)
    }

    /// The same folder name with no flag after it: the path runs to the end of the
    /// line, so nothing of the folder name is left.
    func testFolderNameWithADashAndNoFlagTakesTheRestOfTheLine() {
        XCTAssertEqual(LogRedactor.text(from: ["error: /Users/a/My - Folder/x.crx not found"]),
                       "error: <path>")
    }

    /// A short flag is still a flag, so the path stops before it.
    func testShortFlagStopsThePath() {
        let text = LogRedactor.text(from: ["$ viaduct /Users/a/x.crx -o /tmp/out"])

        XCTAssertTrue(text.hasPrefix("$ viaduct <path> -o"), text)
        XCTAssertFalse(text.contains("/Users/"), text)
    }

    /// The price of the rule above: with no flag to stop at, the rest of the line
    /// goes with the path. Losing a word beats leaking the account name.
    func testPathWithNoFlagAfterItTakesTheRestOfTheLine() {
        XCTAssertEqual(LogRedactor.text(from: ["error: /Users/a/b.crx not found"]), "error: <path>")
    }

    func testLineWithoutAPathIsUnchanged() {
        let line = "engine exited with code 1"

        XCTAssertEqual(LogRedactor.text(from: [line]), line)
    }

    // MARK: - Names that are not paths

    /// The account's short name can reach the log without a path around it, and it
    /// identifies the person just as well as the path does.
    func testAccountNameIsReplacedWhereverItStands() {
        let text = LogRedactor.text(from: ["pluginkit: registered for merlin",
                                           "owner merlin owns the folder"],
                                    names: ["merlin"])

        XCTAssertFalse(text.contains("merlin"), text)
        XCTAssertEqual(text.components(separatedBy: "<user>").count - 1, 2, text)
    }

    /// The name is matched as a whole word, so an account called `duc` does not eat
    /// the word `Duck` out of the app's own name.
    func testAccountNameDoesNotEatLongerWords() {
        let text = LogRedactor.text(from: ["Agent Duck converted the extension"], names: ["duc"])

        XCTAssertEqual(text, "Agent Duck converted the extension")
    }

    /// A name too short to identify anyone is left alone: replacing every `a` in
    /// the log would shred the report it is meant to explain.
    func testVeryShortNameIsLeftAlone() {
        let text = LogRedactor.text(from: ["a run failed"], names: ["a"])

        XCTAssertEqual(text, "a run failed")
    }

    /// A signing identity carries the person's full name. The team id is what a
    /// signing failure is read for, so it stays.
    func testSigningIdentityKeepsTheTeamIdAndDropsTheName() {
        let text = LogRedactor.text(from: ["Signing Identity: Apple Development: Jane Doe (ABCDE12345)"])

        XCTAssertEqual(text, "Signing Identity: Apple Development: <name> (ABCDE12345)")
    }

    func testDeveloperIdIdentityKeepsTheTeamIdAndDropsTheName() {
        let text = LogRedactor.text(from: ["Authority=Developer ID Application: Jane Doe (ABCDE12345)"])

        XCTAssertEqual(text, "Authority=Developer ID Application: <name> (ABCDE12345)")
    }

    /// The flags are what the report is read for, so a line of them comes through
    /// untouched.
    func testFlagsAreNotMistakenForNames() {
        let line = "$ viaduct --install --team ABCDE12345 --output /tmp/x"

        XCTAssertEqual(LogRedactor.text(from: [line], names: ["merlin"]),
                       "$ viaduct --install --team ABCDE12345 --output <path>")
    }

    // MARK: - One string

    /// The subject line goes through the same rule as the log, so the redaction is
    /// reachable for a single string.
    func testSingleStringIsRedacted() {
        XCTAssertEqual(LogRedactor.redact("Could not read /Users/a/x.crx"), "Could not read <path>")
    }

    func testEmptyInputIsEmpty() {
        XCTAssertEqual(LogRedactor.text(from: []), "")
        XCTAssertEqual(LogRedactor.redact(""), "")
    }

    /// The whole log goes into the report, so nothing is dropped from the front.
    func testEveryLineIsKept() {
        let lines = (0..<300).map { "line \($0)" }

        let out = LogRedactor.text(from: lines).components(separatedBy: "\n")

        XCTAssertEqual(out.count, 300)
        XCTAssertEqual(out.first, "line 0")
        XCTAssertEqual(out.last, "line 299")
    }

    // MARK: - Host name

    /// macOS names a Mac `<Full Name>-MacBook-Pro.local` by default, so the host
    /// name usually carries the person's name. The report claims it does not.
    func testHostNameIsReplaced() {
        let host = "Merlin-Dumbledore-MacBook-Pro.local"

        let out = LogRedactor.redact("codesign: host \(host) rejected", names: [], hosts: [host])

        XCTAssertFalse(out.contains("Dumbledore"), out)
        XCTAssertFalse(out.contains(host), out)
        XCTAssertTrue(out.contains("<host>"), out)
    }

    /// The short form, without `.local`, is what a log line usually carries.
    func testHostNameWithoutTheLocalSuffixIsReplaced() {
        let host = "Merlin-Dumbledore-MacBook-Pro"

        let out = LogRedactor.redact("ssh: \(host) unreachable", names: [], hosts: [host])

        XCTAssertFalse(out.contains("Dumbledore"), out)
        XCTAssertTrue(out.contains("<host>"), out)
    }

    /// The host name is replaced before the name rule runs, so the name inside it
    /// is not shredded into `<user>-<user>-MacBook-Pro` first.
    func testHostNameIsReplacedBeforeTheNameRule() {
        let out = LogRedactor.redact("host Merlin-Dumbledore-MacBook-Pro.local",
                                     names: ["Merlin", "Dumbledore"],
                                     hosts: ["Merlin-Dumbledore-MacBook-Pro.local"])

        XCTAssertEqual(out, "host <host>")
    }

    /// The default list is the machine's own name, in both forms, so a log line
    /// that carries it is covered without the caller passing anything.
    func testTheMachinesOwnNameIsCoveredByDefault() throws {
        let host = ProcessInfo.processInfo.hostName
        try XCTSkipIf(host.isEmpty, "this machine reports no host name")

        let out = LogRedactor.redact("host \(host) rejected", names: [])

        XCTAssertFalse(out.contains(host), out)
        XCTAssertTrue(out.contains("<host>"), out)
    }

    // MARK: - file:// URLs

    /// A `file://` URL has three slashes in a row, so the lookbehind that keeps
    /// `https://` out of the path rule also kept every `file://` path in.
    func testFileURLPathIsReplaced() {
        let out = LogRedactor.redact("loading file:///Users/x/Projects/secret-ext/manifest.json")

        XCTAssertFalse(out.contains("secret-ext"), out)
        XCTAssertFalse(out.contains("/Users/x"), out)
        XCTAssertTrue(out.contains("file://<path>"), out)
    }

    /// The new rule is anchored on `file://`, so an ordinary URL still survives.
    func testFileRuleLeavesHTTPSAlone() {
        let line = "https://github.com/SmithWinter/Vibeduck-releases"

        XCTAssertEqual(LogRedactor.redact(line), line)
    }

    // MARK: - Full name

    /// `NSFullUserName()` is the person's full name. Only the short account name
    /// was covered, so the full name went through everywhere except right after a
    /// signing identity prefix.
    func testFullUserNameIsReplaced() {
        let out = LogRedactor.redact("owner Merlin Dumbledore signed", names: ["Merlin Dumbledore"])

        XCTAssertFalse(out.contains("Dumbledore"), out)
        XCTAssertFalse(out.contains("Merlin"), out)
    }

    /// The full name is split on spaces, so either half is covered on its own.
    func testAccountNamesCoverTheFullNameAndItsParts() throws {
        let full = NSFullUserName()
        try XCTSkipIf(full.isEmpty, "this machine reports no full name")

        let names = LogRedactor.accountNames

        XCTAssertTrue(names.contains(full), "\(full) is missing from \(names)")
        for part in full.split(separator: " ").map(String.init) where part.count >= 3 {
            XCTAssertTrue(names.contains(part), "\(part) is missing from \(names)")
        }
    }

    /// And the default list is what `redact` uses, so the full name goes without
    /// the caller passing anything.
    func testFullNameIsReplacedByDefault() throws {
        let full = NSFullUserName()
        try XCTSkipIf(full.count < 3, "this machine reports no full name")

        let out = LogRedactor.redact("owner \(full) signed")

        XCTAssertFalse(out.contains(full), out)
    }
}
