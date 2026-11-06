import SwiftUI

/// One version heading from the bundled CHANGELOG.md.
struct ChangelogRelease: Identifiable {
    let id = UUID()
    /// The text before the separator in `## <version> — <detail>`.
    let version: String
    /// The date and note after the separator, shown as a caption.
    let detail: String
    /// The operation line written under the version heading, as inline Markdown.
    /// Empty when the release has none.
    let summary: String
    let sections: [ChangelogSection]
}

/// A `### <title>` group inside a release. An empty title holds bullets that
/// sit directly under the version heading.
struct ChangelogSection: Identifiable {
    let id = UUID()
    let title: String
    let bullets: [ChangelogBullet]
}

struct ChangelogBullet: Identifiable {
    let id = UUID()
    /// Raw Markdown for the bullet text, rendered inline when shown.
    let text: String
    /// An indented `- ` line, shown under the bullet above it.
    let nested: Bool
}

enum Changelog {
    /// The changelog in the app's running language, parsed once: CHANGELOG.vi.md
    /// when Vietnamese is the active localization, otherwise CHANGELOG.md. Nil when
    /// the resource is missing or holds no releases, so the caller can hide the section.
    static let bundled: [ChangelogRelease]? = {
        let vietnamese = Bundle.main.preferredLocalizations.first == "vi"
        let url = (vietnamese ? Bundle.main.url(forResource: "CHANGELOG.vi", withExtension: "md") : nil)
            ?? Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let releases = parse(text)
        return releases.isEmpty ? nil : releases
    }()

    /// Line-based parser for the subset of Markdown the changelog uses: `## `
    /// releases, a plain paragraph right under the heading as the summary, `### `
    /// sections, and `- ` bullets. Everything else is ignored.
    static func parse(_ markdown: String) -> [ChangelogRelease] {
        var releases: [ChangelogRelease] = []
        var version: String?
        var detail = ""
        var summary = ""
        var sections: [ChangelogSection] = []
        var sectionTitle: String?
        var bullets: [ChangelogBullet] = []

        func closeSection() {
            if !bullets.isEmpty {
                sections.append(ChangelogSection(title: sectionTitle ?? "", bullets: bullets))
            }
            sectionTitle = nil
            bullets = []
        }

        func closeRelease() {
            closeSection()
            if let version {
                releases.append(ChangelogRelease(version: version, detail: detail,
                                                 summary: summary, sections: sections))
            }
            version = nil
            detail = ""
            summary = ""
            sections = []
        }

        for raw in markdown.components(separatedBy: .newlines) {
            let indent = raw.prefix { $0 == " " }.count
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("## ") {
                closeRelease()
                let parts = String(line.dropFirst(3)).components(separatedBy: " — ")
                version = parts[0]
                detail = parts.dropFirst().joined(separator: " — ")
            } else if line.hasPrefix("### ") {
                closeSection()
                sectionTitle = String(line.dropFirst(4))
            } else if line.hasPrefix("- ") {
                bullets.append(ChangelogBullet(text: String(line.dropFirst(2)), nested: indent > 0))
            } else if !line.isEmpty, version != nil, sections.isEmpty, sectionTitle == nil,
                      bullets.isEmpty {
                // Only the paragraph between the version heading and its first
                // section counts; the file's own intro has no release yet.
                summary = summary.isEmpty ? line : summary + " " + line
            }
        }
        closeRelease()
        return releases
    }
}

/// The changelog body: the newest release starts open, older ones start collapsed.
struct ChangelogView: View {
    let releases: [ChangelogRelease]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            ForEach(Array(releases.enumerated()), id: \.element.id) { index, release in
                if index > 0 {
                    Divider().overlay(Theme.Colors.hairlineSoft)
                }
                ReleaseDisclosure(release: release, startsExpanded: index == 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ReleaseDisclosure: View {
    let release: ChangelogRelease
    @State private var expanded: Bool

    init(release: ChangelogRelease, startsExpanded: Bool) {
        self.release = release
        _expanded = State(initialValue: startsExpanded)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                if !release.summary.isEmpty {
                    Text(ChangelogSectionView.inline(release.summary))
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(release.sections) { section in
                    ChangelogSectionView(section: section)
                }
            }
            .padding(.top, Theme.Space.sm)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.sm) {
                Text(release.version)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                if !release.detail.isEmpty {
                    Text(release.detail)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { expanded.toggle() }
        }
    }
}

private struct ChangelogSectionView: View {
    let section: ChangelogSection

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            if !section.title.isEmpty {
                Text(section.title.uppercased())
                    .tracked()
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
            }
            ForEach(section.bullets) { bullet in
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.sm) {
                    Text("•")
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.mute)
                    Text(Self.inline(bullet.text))
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, bullet.nested ? Theme.Space.lg : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Bold and `code` spans in a bullet. Text that fails to parse shows as plain text.
    static func inline(_ markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }
}
