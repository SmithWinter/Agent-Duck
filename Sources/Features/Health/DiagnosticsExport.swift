import AppKit
import UniformTypeIdentifiers

/// Gathers the machine's state into one text report the user attaches to a bug
/// report. It sends nothing itself: it only builds the text, and the file is
/// written where the user picks. A report leaves the Mac only when the user
/// presses a button — the one-click send.
enum DiagnosticsExport {
    struct Input {
        let appVersion: String
        let build: String
        let macOS: String
        let arch: String
        let engineVersion: String?
        let xcodeStatus: String
        let signingTeam: String?
        let records: [ConversionRecord]
        let issues: [ConversionRecord.ID: ExtensionResigner.Health]
        let log: [String]
        let menuBar: [String]
    }

    /// The report as text. A pure function: it reads no global state, so it is
    /// testable.
    ///
    /// The file is meant to be handed to someone else, so it must not identify the
    /// Mac or the person using it. The log is the one section that could: the
    /// engine's command line starts with the input path, usually `/Users/<name>/…`,
    /// which carries the account name and wherever the user keeps their extensions.
    /// `LogRedactor` replaces every absolute path with `<path>`, the account's own
    /// name with `<user>` and the name inside a signing identity with `<name>`, and
    /// leaves the rest of the line alone, so the flags and the team id — what the
    /// report is actually for — survive. No account name and no host name reach the
    /// file, and the only names in it are the extensions' own.
    ///
    /// The log is cut to its key lines before it goes in. A form endpoint takes a
    /// bounded payload, and one conversion can write thousands of lines of build
    /// chatter; `ReportExcerpt` keeps the head, every line that carries an error
    /// signal, and the tail, and the header says how many lines were left out.
    /// Redaction runs after the cut, so the excerpt is chosen from the lines the
    /// tools wrote rather than from their rewritten form.
    static func report(_ input: Input) -> String {
        var sections: [String] = []

        sections.append("Agent Duck Diagnostics\nGenerated: \(timestamp())")

        sections.append("""
        App
          Version: \(input.appVersion) (\(input.build))
          macOS: \(input.macOS) (\(input.arch))
        """)

        sections.append("""
        Engine
          Version: \(input.engineVersion ?? "not installed")
        """)

        sections.append("""
        Xcode
          Status: \(input.xcodeStatus)
          Signing team: \(input.signingTeam ?? "none")
        """)

        var extensions = ["Extensions (\(input.records.count))"]
        for record in input.records {
            extensions.append("  - \(record.name) — \(problem(for: record, in: input.issues))")
        }
        sections.append(extensions.joined(separator: "\n"))

        var menuBar = ["Menu bar (last \(input.menuBar.count) events)"]
        if input.menuBar.isEmpty {
            menuBar.append("  (empty)")
        } else {
            menuBar.append(contentsOf: input.menuBar.map { "  \($0)" })
        }
        sections.append(menuBar.joined(separator: "\n"))

        let excerpt = ReportExcerpt.keyLines(from: input.log)
        let header = excerpt.dropped > 0
            ? "Log (\(input.log.count) lines, \(excerpt.dropped) omitted)"
            : "Log (\(input.log.count) line\(input.log.count == 1 ? "" : "s"))"
        var log = [header]
        // Redacted after the cut, not before: redaction rewrites lines, and the
        // excerpt is chosen from the lines the tools actually wrote.
        let text = LogRedactor.text(from: excerpt.kept)
        if text.isEmpty {
            log.append("  (empty)")
        } else {
            log.append(text)
        }
        sections.append(log.joined(separator: "\n"))

        return sections.joined(separator: "\n\n") + "\n"
    }

    /// The live state, gathered. Separate from `save()` so a report can be built
    /// without asking where to put it — the one-click send posts it instead.
    @MainActor
    static func liveInput() -> Input {
        let vm = ConverterViewModel.shared
        return Input(
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
            macOS: ProcessInfo.processInfo.operatingSystemVersionString,
            arch: architecture,
            engineVersion: NativeEngine.version,
            xcodeStatus: xcodeStatusText(vm.xcodeStatus),
            signingTeam: vm.signingTeam?.id,
            records: vm.history.records,
            issues: ExtensionHealthMonitor.shared.issues,
            log: vm.logLines,
            menuBar: MenuBarDiagnostics.shared.lines())
    }

    /// Gathers the live state, asks where to save, writes the file. Called from
    /// the Help menu.
    @MainActor
    static func save() {
        let input = liveInput()

        // The app lives in the menu bar, so the panel needs the regular policy and
        // the front position before it opens, or it comes up behind another window.
        // The hold keeps a refresh() posted by the activation from taking the
        // policy back down before the panel is up.
        ActivationPolicy.beginPresentation()
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Agent Duck-Diagnostics-\(fileStamp()).txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try report(input).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            show(title: T("diagnostics.failed.title"), body: T("diagnostics.failed.body"))
            return
        }
        show(title: T("diagnostics.saved.title"), body: T("diagnostics.saved.body", url.path))
    }

    /// What is wrong with one record, in the words the Settings rows use. A record
    /// the monitor has nothing on is healthy.
    private static func problem(for record: ConversionRecord,
                                in issues: [ConversionRecord.ID: ExtensionResigner.Health]) -> String {
        guard let health = issues[record.id], health != .ok else { return "ok" }
        return "\(health.rawValue): \(health.problem)"
    }

    /// The gate's own wording, so the report says what the user is looking at.
    /// Ready has no guidance text, so it gets the plain word.
    @MainActor
    private static func xcodeStatusText(_ status: CLIRunner.XcodeStatus) -> String {
        let message = ConverterViewModel.xcodeMessage(for: status)
        return message.isEmpty ? "ready" : message
    }

    /// ISO 8601 in UTC, the one form that reads the same in every locale.
    private static func timestamp(_ now: Date = Date()) -> String {
        ISO8601DateFormatter().string(from: now)
    }

    /// `yyyy-MM-dd`, so a folder of reports sorts by day.
    private static func fileStamp(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: now)
    }

    /// The slice this process is running, which is what a build failure depends on.
    private static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }

    /// One-button notice. AppKit supplies the OK button, as the app's other alerts do.
    @MainActor
    private static func show(title: String, body: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body
        alert.runModal()
    }
}
