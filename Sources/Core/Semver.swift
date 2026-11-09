import Foundation

/// Semantic-version ordering for the version gates on engine flags and the
/// Welcome screen.
enum Semver {
    /// Whether `a` sorts before `b` by semver precedence. Build metadata is
    /// ignored, and a prerelease sorts before its release (`1.2.0-beta` < `1.2.0`).
    static func isLess(_ a: String, _ b: String) -> Bool {
        let va = parse(a), vb = parse(b)
        for i in 0..<max(va.core.count, vb.core.count) {
            let x = i < va.core.count ? va.core[i] : 0
            let y = i < vb.core.count ? vb.core[i] : 0
            if x != y { return x < y }
        }
        switch (va.prerelease.isEmpty, vb.prerelease.isEmpty) {
        case (true, _): return false
        case (false, true): return true
        case (false, false): return comparePrerelease(va.prerelease, vb.prerelease) < 0
        }
    }

    private static func parse(_ v: String) -> (core: [Int], prerelease: [String]) {
        let withoutBuild = v.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? v
        let parts = withoutBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let core = (parts.first.map(String.init) ?? "")
            .split(separator: ".").map { Int($0) ?? 0 }
        let prerelease = parts.count > 1
            ? parts[1].split(separator: ".").map(String.init)
            : []
        return (core, prerelease)
    }

    /// Compare dot-separated prerelease identifiers. Numeric identifiers compare
    /// as numbers, sort below alphanumeric ones, and a longer list wins a tie.
    private static func comparePrerelease(_ a: [String], _ b: [String]) -> Int {
        for (x, y) in zip(a, b) where x != y {
            switch (Int(x), Int(y)) {
            case let (p?, q?): return p < q ? -1 : 1
            case (_?, nil): return -1
            case (nil, _?): return 1
            default: return x < y ? -1 : 1
            }
        }
        if a.count == b.count { return 0 }
        return a.count < b.count ? -1 : 1
    }
}
