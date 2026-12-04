import SwiftUI
import WidgetKit

/// The widget's two sizes: the last conversion and its status on top, the running
/// total at the bottom. The medium size has room to say the status in words; the
/// small one keeps the same lines, tighter.
struct ConversionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ConversionEntry

    var body: some View {
        Group {
            if let run = entry.snapshot?.lastRun {
                runView(run, total: entry.snapshot?.totalCount ?? 0)
            } else {
                emptyView
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func runView(_ run: WidgetSnapshot.LastRun, total: Int) -> some View {
        let done = run.status == .done
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: done ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .foregroundStyle(done ? Color.green : Color.orange)
                Text(done ? LocalizedStringKey("Done") : LocalizedStringKey("Failed"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(run.name)
                .font(family == .systemSmall ? .headline : .title3.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Text(run.finishedAt, style: .relative)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("\(total) converted")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var emptyView: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: "shippingbox")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("No conversions yet")
                .font(.headline)
            Text("Convert an extension in Agent Duck and it shows up here.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
