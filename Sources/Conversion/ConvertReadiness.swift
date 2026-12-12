import Foundation

/// Whether this install can convert at all: the engine binary, the host template
/// a conversion is assembled from, and `codesign`, which every conversion signs
/// with. It reads structure only — nothing is run, nothing is written — so it
/// answers in one pass over a few paths.
///
/// Measured once per launch: the app bundle cannot change while the app runs, so
/// there is no invalidation, unlike `ToolchainProbe`, whose answer changes when
/// the user installs Xcode or signs in.
final class ConvertReadiness: @unchecked Sendable {
    static let shared = ConvertReadiness(check: ConvertReadiness.checkInstalled)

    /// What a check found. `isReady` is derived, so a field cannot disagree with
    /// it: a screen that colours the engine line from `isReady` and the diagnosis
    /// from `templateState` always says the same thing twice.
    struct Snapshot: Equatable, Sendable {
        /// The engine binary resolves and is executable. `NativeEngine` decides
        /// what counts as one, because it is what will launch it.
        let engineReady: Bool
        /// The host template's structure, and which part is wrong when it is not
        /// `.ok`.
        let templateState: TemplateState
        /// `/usr/bin/codesign` is there and executable. It ships with macOS, so a
        /// false here is a broken system rather than a broken app install.
        let codesignReady: Bool

        var isReady: Bool { engineReady && templateState == .ok && codesignReady }
    }

    /// The template's structure. The engine refuses a template that is not `.ok`
    /// before it copies anything, so a broken one fails the conversion; the app
    /// checks the same shape here to say so up front.
    enum TemplateState: Equatable, Sendable {
        case ok
        /// The template folder is not there at all.
        case missing
        /// The template folder is there, but not something the assembly can fill.
        case broken(Broken)

        enum Broken: Equatable, Sendable {
            /// No `HostTemplate.app` in the template folder.
            case noApp
            /// The app is there but has no `Contents/Info.plist`.
            case noInfoPlist
            /// The `Info.plist` carries no `VDTemplateVersion` stamp, or it cannot
            /// be read. Only the stamp's presence is checked: its value is the
            /// engine's to compare at convert time, so the version constant lives
            /// in one place and this app cannot disagree with it.
            case noStamp
            /// `Contents/PlugIns` does not hold the one `.appex` the extension is
            /// staged into — none, or several.
            case noAppex
        }
    }

    // MARK: - Where the components live

    /// The template folder, relative to `Contents/Resources`:
    /// `Contents/Resources/engine/host-template`, beside the engine binary.
    /// `HostTemplate.directoryName` in `Engine/Sources/EngineCore/HostTemplate.swift`
    /// is the source of truth for this layout — the engine reads it at convert
    /// time, and the two have to agree.
    static let templateDirectory = "engine/host-template"

    /// The product name the template project builds, from the same file
    /// (`HostTemplate.appFileName`). Named again here rather than imported,
    /// because the engine is a separate binary the app never links.
    static let templateAppName = "HostTemplate.app"

    /// The `Info.plist` key the engine stamps the template's layout version into
    /// (`HostTemplate.versionKey`).
    static let templateVersionKey = "VDTemplateVersion"

    /// The signer macOS ships. Every conversion runs it.
    static let codesignPath = "/usr/bin/codesign"

    // MARK: - The check

    /// The live check, against the bundle this app runs from.
    static let checkInstalled: @Sendable () -> Snapshot = {
        Snapshot(engineReady: NativeEngine.bundledBinary != nil,
                 templateState: templateState(in: Bundle.main.resourceURL),
                 codesignReady: isExecutable(codesignPath))
    }

    /// The same check with every location handed in, so a test can point it at a
    /// fixture: `resources` stands in for `Contents/Resources`, `engine` for what
    /// `NativeEngine` resolved inside it, and `codesign` for the signer.
    static func check(resources: URL?, engine: URL?, codesign: URL) -> Snapshot {
        Snapshot(engineReady: engine != nil,
                 templateState: templateState(in: resources),
                 codesignReady: isExecutable(codesign.path))
    }

    /// The template's state inside `resources`, in the order the engine checks it:
    /// the folder, the app, its `Info.plist`, the stamp, then the appex.
    static func templateState(in resources: URL?) -> TemplateState {
        let fileManager = FileManager.default
        guard let resources else { return .missing }
        let folder = resources.appendingPathComponent(templateDirectory, isDirectory: true)
        guard isDirectory(folder, fileManager) else { return .missing }

        let app = folder.appendingPathComponent(templateAppName, isDirectory: true)
        guard isDirectory(app, fileManager) else { return .broken(.noApp) }

        let plist = app.appendingPathComponent("Contents/Info.plist", isDirectory: false)
        guard fileManager.fileExists(atPath: plist.path) else { return .broken(.noInfoPlist) }
        guard hasStamp(at: plist) else { return .broken(.noStamp) }

        let plugins = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let appexes = ((try? fileManager.contentsOfDirectory(
            at: plugins,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []).filter { $0.pathExtension == "appex" }
        // Exactly one, which is what the engine fills: it refuses a template with
        // none or with several, so a second appex here is a broken install and not
        // a ready one.
        guard appexes.count == 1 else { return .broken(.noAppex) }
        return .ok
    }

    private static func isDirectory(_ url: URL, _ fileManager: FileManager) -> Bool {
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    /// Whether the plist names the stamp at all, whatever value it carries. A
    /// plist that cannot be parsed has no readable stamp, which reads the same.
    private static func hasStamp(at plist: URL) -> Bool {
        guard let data = try? Data(contentsOf: plist),
              let object = try? PropertyListSerialization.propertyList(
                  from: data, options: [], format: nil
              ),
              let dictionary = object as? [String: Any]
        else { return false }
        return dictionary[templateVersionKey] != nil
    }

    private static func isExecutable(_ path: String) -> Bool {
        FileManager.default.isExecutableFile(atPath: path)
    }

    // MARK: - Caching

    private let check: @Sendable () -> Snapshot
    private let lock = NSLock()
    private var cached: Snapshot?

    /// Injectable the way `ToolchainProbe` is: the live check reads this app's
    /// bundle, a test hands in its fixture's.
    init(check: @escaping @Sendable () -> Snapshot) {
        self.check = check
    }

    /// The snapshot, measured off the main actor on the first call and cached
    /// after it. Two callers can race to that first measurement; both measured the
    /// same unchanged bundle, so either answer is the one to keep.
    func snapshot() async -> Snapshot {
        if let cached = locked({ cached }) { return cached }
        let measured = await ToolchainProbe.measureOffMain(check)
        return locked {
            if let cached { return cached }
            cached = measured
            return measured
        }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
