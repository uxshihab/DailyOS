import SwiftUI
import WidgetKit

@main
struct DailyOSWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        HabitsWidget()
    }
}

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// Reads the snapshot DailyOS writes, and plans an entry for each moment the content
/// changes on its own (a reminder coming due, midnight). DailyOS asks WidgetKit to reload
/// whenever its data changes.
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: .gallerySample(now: Date()))
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        let stored = WidgetStore.shared?.readSnapshot()
        // The widget gallery shows a sample until DailyOS has written real data.
        let snapshot = context.isPreview ? (stored ?? .gallerySample(now: Date())) : stored
        completion(SnapshotEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetStore.shared?.readSnapshot()
        let dates = snapshot?.timelineDates(from: now) ?? [now]
        completion(Timeline(entries: dates.map { SnapshotEntry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyOSToday", provider: SnapshotProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Today's progress and your next reminder, with a Done button.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        TodayWidgetContent(snapshot: entry.snapshot, date: entry.date, family: family)
            .containerBackground(.fill.tertiary, for: .widget)
            .widgetURL(DeepLink.today.url)
    }
}

struct HabitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyOSHabits", provider: SnapshotProvider()) { entry in
            HabitsWidgetView(entry: entry)
        }
        .configurationDisplayName("Habits")
        .description("Today's habits. Click one to log it.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct HabitsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        HabitsWidgetContent(snapshot: entry.snapshot, date: entry.date, family: family)
            .containerBackground(.fill.tertiary, for: .widget)
            .widgetURL(DeepLink.habits.url)
    }
}
