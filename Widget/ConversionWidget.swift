import SwiftUI
import WidgetKit

/// What the widget draws: the snapshot the app last wrote, and the time it was read.
struct ConversionEntry: TimelineEntry {
    let date: Date
    /// Nil until a run has finished on this Mac, or when the snapshot file has
    /// not been written yet. The views draw their empty state either way.
    let snapshot: WidgetSnapshot?
}

/// Reads the shared snapshot file.
///
/// The app reloads timelines itself after every run, so there is nothing to poll
/// for: one entry per refresh, and `.atEnd` asks for the next one only when the
/// provider has run out of entries.
struct ConversionTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ConversionEntry {
        ConversionEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ConversionEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ConversionEntry>) -> Void) {
        completion(Timeline(entries: [currentEntry()], policy: .atEnd))
    }

    private func currentEntry() -> ConversionEntry {
        ConversionEntry(date: Date(), snapshot: WidgetSnapshotStore.current()?.read())
    }
}

struct ConversionWidget: Widget {
    static let kind = "ConversionStatus"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ConversionTimelineProvider()) { entry in
            ConversionWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Agent Duck"))
        .description(Text("The last extension you converted, and how many you have done."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
