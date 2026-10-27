import SwiftUI
import AppKit

/// App self-updating, checking GitHub Releases for SmithWinter/viaduct-opengui.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    private let repo = "SmithWinter/viaduct-opengui"

    @Published var isChecking = false
    @Published var updateAvailable = false
    @Published var latestVersion: String?
    @Published var latestReleaseURL: URL?
    @Published var statusText: String?

    // Preference: automatically check for updates
    @AppStorage("automaticallyChecksForUpdates") var automaticallyChecksForUpdates: Bool = true

    /// Busy check so background checks don't interfere with active conversions
    var isBusy: () -> Bool = { false }

    struct GitHubRelease: Decodable {
        let tagName: String
        let htmlUrl: String
        let name: String?
        let body: String?

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlUrl = "html_url"
            case name
            case body
        }
    }

    private init() {
        if automaticallyChecksForUpdates {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                self?.checkForUpdates(userInitiated: false)
            }
        }
    }

    func checkForUpdates(userInitiated: Bool = true) {
        guard !isChecking else { return }
        if !userInitiated && isBusy() { return }

        isChecking = true
        if userInitiated {
            statusText = "Checking…"
        }

        Task {
            defer { self.isChecking = false }
            do {
                guard let url = URL(string: "https://api.github.com/repos/\(self.repo)/releases/latest") else {
                    return
                }
                var req = URLRequest(url: url)
                req.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
                req.setValue("ViaductOpenGUI", forHTTPHeaderField: "User-Agent")

                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse else {
                    if userInitiated { self.showTransientStatus("Check failed") }
                    return
                }

                if http.statusCode == 404 {
                    // No releases published yet on the repo
                    if userInitiated {
                        self.showTransientStatus("Up to date")
                    } else {
                        self.statusText = nil
                    }
                    return
                }

                guard http.statusCode == 200 else {
                    if userInitiated { self.showTransientStatus("Check failed (HTTP \(http.statusCode))") }
                    return
                }

                let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
                let rawTag = release.tagName.trimmingCharacters(in: .whitespacesAndNewlines)
                let remoteVersion = rawTag.hasPrefix("v") ? String(rawTag.dropFirst()) : rawTag

                let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"

                if Self.isVersion(remoteVersion, greaterThan: currentVersion) {
                    self.updateAvailable = true
                    self.latestVersion = remoteVersion
                    self.latestReleaseURL = URL(string: release.htmlUrl) ?? URL(string: "https://github.com/\(self.repo)/releases/latest")
                    self.statusText = "v\(remoteVersion) available"
                } else {
                    self.updateAvailable = false
                    self.latestVersion = nil
                    self.latestReleaseURL = nil
                    if userInitiated {
                        self.showTransientStatus("Up to date")
                    } else {
                        self.statusText = nil
                    }
                }
            } catch {
                if userInitiated {
                    self.showTransientStatus("Check failed")
                }
            }
        }
    }

    private func showTransientStatus(_ text: String) {
        statusText = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            if self?.statusText == text {
                self?.statusText = nil
            }
        }
    }

    /// Semver comparison: returns true if v1 > v2
    static func isVersion(_ v1: String, greaterThan v2: String) -> Bool {
        let p1 = v1.split(separator: ".").compactMap { Int($0) }
        let p2 = v2.split(separator: ".").compactMap { Int($0) }
        let count = max(p1.count, p2.count)
        for i in 0..<count {
            let n1 = i < p1.count ? p1[i] : 0
            let n2 = i < p2.count ? p2[i] : 0
            if n1 > n2 { return true }
            if n1 < n2 { return false }
        }
        return false
    }
}
