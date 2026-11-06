import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Advanced flags a conversion can pass to the engine. Stored in UserDefaults
/// under `advanced.*` so the Settings card and `ConvertOptions` read the same
/// values.
struct AdvancedConversionSettings: Equatable {
    enum Key {
        static let debugBuild = "advanced.debugBuild"
        static let overridePanelQuery = "advanced.overridePanelQuery"
        static let panelQuery = "advanced.panelQuery"
        static let pageScriptPath = "advanced.pageScriptPath"
    }

    var debugBuild = false
    var overridePanelQuery = false
    var panelQuery = ""
    var pageScriptPath = ""

    /// The values as saved right now. Read when a conversion starts, so a change
    /// in Settings applies to the next run.
    static var current: AdvancedConversionSettings {
        let d = UserDefaults.standard
        return AdvancedConversionSettings(
            debugBuild: d.bool(forKey: Key.debugBuild),
            overridePanelQuery: d.bool(forKey: Key.overridePanelQuery),
            panelQuery: d.string(forKey: Key.panelQuery) ?? "",
            pageScriptPath: d.string(forKey: Key.pageScriptPath) ?? "")
    }

    /// Where the engine looks for `<chrome-id>.js` page scripts (CLI 1.18.0+).
    static var pageScriptsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".viaduct/page-scripts", isDirectory: true)
    }
}

// MARK: - Settings card

/// The Advanced conversion card on the General page. Each option is disabled
/// with a note when the installed engine predates the flag, so a switch never
/// looks live while it would do nothing.
struct AdvancedConversionCard: View {
    @AppStorage(AdvancedConversionSettings.Key.debugBuild) private var debugBuild = false
    @AppStorage(AdvancedConversionSettings.Key.overridePanelQuery) private var overridePanelQuery = false
    @AppStorage(AdvancedConversionSettings.Key.panelQuery) private var panelQuery = ""
    @AppStorage(AdvancedConversionSettings.Key.pageScriptPath) private var pageScriptPath = ""

    private func supported(_ minimum: String) -> Bool {
        CLIRunner.cliAtLeast(minimum, version: CLIRunner.cliVersion)
    }

    var body: some View {
        SettingsSection(title: "Gadget lab", symbol: "wrench.and.screwdriver") {
            Toggle("Debug build", isOn: $debugBuild)
                .toggleStyle(.glass)
                .disabled(!supported(CLIRunner.Feature.debugBuild))
            caption("Plants a wiretap in converted extensions so you can read their logs. For hunting bugs only. Convert again without it for everyday use.")
            needsNote(CLIRunner.Feature.debugBuild)

            Divider().overlay(Theme.Colors.hairlineSoft)

            Toggle("Override side-panel query", isOn: $overridePanelQuery)
                .toggleStyle(.glass)
                .disabled(!supported(CLIRunner.Feature.panelQuery))
            TextField("Query string", text: $panelQuery)
                .textFieldStyle(GlassTextFieldStyle())
                .disabled(!overridePanelQuery || !supported(CLIRunner.Feature.panelQuery))
            caption("What the side panel gets as its query when Safari shows it as a popover. Leave it empty and it opens bare.")
            needsNote(CLIRunner.Feature.panelQuery)

            Divider().overlay(Theme.Colors.hairlineSoft)

            HStack(spacing: Theme.Space.sm) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Page script")
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.ink)
                    Text(pageScriptLabel)
                        .font(Theme.Font.caption())
                        .foregroundStyle(pageScriptMissing ? Theme.Colors.accentRed : Theme.Colors.mute)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Button("Choose…", action: choosePageScript)
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
                    .disabled(!supported(CLIRunner.Feature.pageScript))
                Button("Clear") { pageScriptPath = "" }
                    .buttonStyle(.raycastGhost)
                    .fixedSize()
                    .disabled(pageScriptPath.isEmpty)
            }
            needsNote(CLIRunner.Feature.pageScript)

            HStack {
                Button("Open the page-scripts stash", action: openPageScriptsFolder)
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
                    .disabled(!supported(CLIRunner.Feature.pageScript))
                Spacer()
            }
            caption("Drop a script named <chrome-id>.js in there and I'll slip it into that extension's pages every time I convert it.")
        }
    }

    private var pageScriptMissing: Bool {
        !pageScriptPath.isEmpty && !FileManager.default.fileExists(atPath: pageScriptPath)
    }

    private var pageScriptLabel: String {
        if pageScriptPath.isEmpty { return String(localized: "None") }
        let name = URL(fileURLWithPath: pageScriptPath).lastPathComponent
        return pageScriptMissing ? String(localized: "\(name) (file not found)") : name
    }

    // LocalizedStringKey, so the literal captions below are looked up in the string catalog.
    private func caption(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(Theme.Font.caption())
            .foregroundStyle(Theme.Colors.mute)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func needsNote(_ minimum: String) -> some View {
        if !supported(minimum) {
            Text("Needs engine \(minimum) or later")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.accentYellow)
        }
    }

    private func choosePageScript() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = UTType(filenameExtension: "js").map { [$0] } ?? []
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Pick a script to slip into every page the extension ships.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pageScriptPath = url.path
    }

    private func openPageScriptsFolder() {
        let dir = AdvancedConversionSettings.pageScriptsDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }
}

// MARK: - Debug log viewer

/// Dumps the persisted debug log of an installed --debug build to a file in
/// the caches folder and opens it. Failures go to an alert with whatever the
/// engine printed, since that is usually the reason.
@MainActor
enum DebugLog {
    static func open(_ record: ConversionRecord) async {
        let name = record.resolvedAppName
        let outcome = await CLIRunner.runOnce(args: ["--logs", name])
        guard let outcome, outcome.0 == 0 else {
            showFailure(outcome?.1)
            return
        }
        do {
            let file = try write(outcome.1, appName: name)
            NSWorkspace.shared.open(file)
        } catch {
            showFailure(error.localizedDescription)
        }
    }

    private static func write(_ text: String, appName: String) throws -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let bundleID = Bundle.main.bundleIdentifier ?? "Vibeduck"
        let dir = caches
            .appendingPathComponent(bundleID, isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        // A name is a user-chosen string; keep it out of path separators.
        let safe = String(appName.map { c in
            c.isLetter || c.isNumber || c == "-" || c == "_" || c == "." ? c : "_"
        })
        let file = dir.appendingPathComponent("\(safe)-\(stamp.string(from: Date())).txt")
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private static func showFailure(_ output: String?) {
        let trimmed = (output ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Couldn't read the debug log")
        if !trimmed.isEmpty {
            // The end of the output is where the engine says what went wrong.
            alert.informativeText = String(trimmed.suffix(2000))
        }
        alert.runModal()
    }
}

/// A button that reads a record's debug log, disabled while the read runs so a
/// second click can't open a second read.
struct DebugLogAction<Label: View>: View {
    let record: ConversionRecord
    @ViewBuilder var label: () -> Label
    @State private var reading = false

    var body: some View {
        Button {
            reading = true
            Task {
                await DebugLog.open(record)
                reading = false
            }
        } label: {
            label()
        }
        .disabled(reading)
    }
}
