import Foundation

/// The file-system side of the settings seed. Stages a copy of an extension with the
/// seed hooked into its background, and deletes copies left behind. Every write
/// lands in a scratch folder first, so a run that fails leaves nothing half-done.
enum Stager {
    private static let manifestName = "manifest.json"

    /// Where seeded copies are staged: the app's Caches folder, under `seeded`. A copy holds the
    /// settings in plain text, so it is deleted when its run ends, and anything
    /// left over from a run that never finished is deleted at launch.
    static var seededRoot: URL {
        AppPaths.cachesRoot.appendingPathComponent("seeded", isDirectory: true)
    }

    /// True when `folder` is a staged copy that carries settings. Those must never
    /// leave the Mac, so export leaves their source out.
    ///
    /// The marker is searched for in the file's bytes, not in a decoded `String`.
    /// `BackgroundHookPatcher` writes the seed as UTF-8 bytes into whatever the file
    /// already was, so a background that is Latin-1 or Shift-JIS becomes a
    /// mixed-encoding file that no longer decodes as UTF-8. A `String` read would
    /// return nil there and this would answer "no seed", which is the answer that
    /// puts the user's `chrome.storage` into an export in plain text.
    static func holdsSeed(_ folder: URL) -> Bool {
        let scripts: Set<String> = ["js", "mjs", "html", "htm"]
        let marker = Data(SeedScriptBuilder.seedMarker.utf8)
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return false
        }
        for case let file as URL in files where scripts.contains(file.pathExtension.lowercased()) {
            guard let data = try? Data(contentsOf: file) else { continue }
            if data.range(of: marker) != nil { return true }
        }
        return false
    }

    /// Deletes every seeded copy. Called at launch, when no run can be using one.
    static func removeLeftoverSeeds(in root: URL = seededRoot) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return }
        do {
            try fm.removeItem(at: root)
        } catch {
            logStorageError("couldn't remove the leftover settings copies: \(error.localizedDescription)")
        }
    }

    /// Copies or unpacks `source` (an unpacked folder, .crx or .zip) into
    /// `seededDir`/<name>/, replacing an earlier copy, and hooks a script carrying
    /// `snapshot` into its background. Returns that folder, which is what to
    /// convert. An empty snapshot is staged without a script.
    static func stage(source: URL, snapshot: ExtensionStorageSnapshot, name: String,
                      in seededDir: URL = seededRoot) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: seededDir, withIntermediateDirectories: true)
        let dest = seededDir.appendingPathComponent(folderName(name), isDirectory: true)

        // Everything happens in a scratch folder next to the destination, so a
        // failure leaves nothing half-done behind (and `source` may itself be the
        // earlier copy), and only the folder that holds manifest.json moves into
        // place, since archives often nest it one level down.
        let work = seededDir.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: work) }
        try unpack(source, into: work)
        StagedFolder.makeOwnerWritable(work)
        guard let root = manifestRoot(in: work) else { throw ExtensionSettingsTransfer.TransferError.unreadableManifest }

        // The Web Store's signed hashes; they stop matching once a file changes.
        let metadata = root.appendingPathComponent("_metadata", isDirectory: true)
        if fm.fileExists(atPath: metadata.path) { try fm.removeItem(at: metadata) }

        // An empty snapshot is staged without a script.
        if let seed = SeedScriptBuilder.seed(for: snapshot) {
            try hookSeed(seed, into: root)
        }

        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: root, to: dest)
        return dest
    }

    /// Writes the patcher's files into the extension at `root`. A path that resolves
    /// to a file inside the extension is written where it resolves, so a link to a
    /// file that is already there is written through rather than replaced.
    private static func hookSeed(_ seed: String, into root: URL) throws {
        guard let manifest = try? Data(contentsOf: root.appendingPathComponent(manifestName)) else {
            throw ExtensionSettingsTransfer.TransferError.unreadableManifest
        }
        let writes = try BackgroundHookPatcher.hookSeed(seed, manifest: [UInt8](manifest)) { path in
            fileInside(root, path).flatMap { try? Data(contentsOf: $0) }.map { [UInt8]($0) }
        }
        for (path, bytes) in writes {
            let url = fileInside(root, path) ?? root.appendingPathComponent(path)
            try Data(bytes).write(to: url, options: .atomic)
        }
    }

    private static func folderName(_ name: String) -> String {
        var cleaned = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            let unsafe = scalar == "/" || scalar == ":" || scalar.properties.generalCategory == .control
            cleaned.append(unsafe ? "-" : scalar)
        }
        var result = String(cleaned).trimmingCharacters(in: .whitespacesAndNewlines)
        while result.hasPrefix(".") { result.removeFirst() }
        // File names are capped at 255 bytes.
        while result.utf8.count > 200 { result.removeLast() }
        return result.isEmpty ? "extension" : result
    }

    private static func unpack(_ source: URL, into work: URL) throws {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: source.path, isDirectory: &isDirectory) else {
            throw ExtensionSettingsTransfer.TransferError.unpackFailed(source.lastPathComponent)
        }
        if isDirectory.boolValue {
            try fm.copyItem(at: source, to: work)
            return
        }
        do {
            try SafeUnzip.extract(source, to: work)
        } catch {
            throw ExtensionSettingsTransfer.TransferError.unpackFailed(source.lastPathComponent)
        }
    }

    /// The folder holding manifest.json: `dir` itself or a real (not symlinked)
    /// folder one level down.
    private static func manifestRoot(in dir: URL) -> URL? {
        let fm = FileManager.default
        if fm.fileExists(atPath: dir.appendingPathComponent("manifest.json").path) { return dir }
        let subfolders = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []
        for sub in subfolders where sub.lastPathComponent != "__MACOSX" {
            let values = try? sub.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
            if fm.fileExists(atPath: sub.appendingPathComponent("manifest.json").path) { return sub }
        }
        return nil
    }

    /// `path` from the manifest as an existing file inside `root`. Nil when it's
    /// missing or leads outside the extension through ".." or a symlink, since
    /// this is about to write to it.
    private static func fileInside(_ root: URL, _ path: String) -> URL? {
        let parts = path.split(separator: "/").filter { $0 != "." }
        guard !parts.isEmpty, !parts.contains("..") else { return nil }
        let url = parts.reduce(root) { $0.appendingPathComponent(String($1)) }.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard url.path.hasPrefix(root.resolvingSymlinksInPath().path + "/"),
              FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else { return nil }
        return url
    }
}
