import SwiftUI

/// The end of a conversion log in a scrolling monospaced block. The failure card
/// and a batch row's log both show it, so the lines a user sees match the log.
struct LogExcerpt: View {
    let lines: [String]

    /// How many lines of the log the excerpt shows, from its end.
    static let lineCount = 20

    /// The last `lineCount` lines of `log`, oldest first.
    static func tail(of log: [String]) -> [String] {
        Array(log.suffix(lineCount))
    }

    var body: some View {
        ScrollView {
            Text(verbatim: lines.joined(separator: "\n"))
                .font(Theme.Font.mono())
                .foregroundStyle(Theme.Colors.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(Theme.Space.sm)
        }
        .frame(maxHeight: 140)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
    }
}
