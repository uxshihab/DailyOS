import SwiftUI
import AppKit
import SwiftData

struct TodayView: View {
    var body: some View {
        // Re-evaluates every minute so "Up next", overdue states and the day itself stay current.
        TimelineView(.everyMinute) { context in
            TodayContent(now: context.date)
        }
    }
}

private struct TodayContent: View {
    let now: Date

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]
    @AppStorage(Prefs.userName) private var userName = ""
    @AppStorage(Prefs.showCompleted) private var showCompleted = true
    @State private var filter: ReminderCategory?
    @State private var width: CGFloat = 1_000

    init(now: Date) {
        self.now = now
        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.endOfDay(for: start)
        _logs = Query(filter: #Predicate<ReminderLog> { $0.occurrenceDate >= start && $0.occurrenceDate < end })
    }

    var body: some View {
        let all = OccurrenceBuilder.occurrences(on: now, reminders: reminders, logs: logs)
        let visible = all.filter { occurrence in
            (filter == nil || occurrence.reminder.category == filter) && (showCompleted || !occurrence.isResolved)
        }
        let isWide = width >= DS.wideLayoutWidth

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                header(all)
                PausedCard(now: now)
                NotificationHealthCard(notifications: app.notifications)

                if let error = app.storageError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .cardStyle()
                }

                if reminders.isEmpty {
                    TodayOnboardingCard()
                } else {
                    TodaySummaryRow(occurrences: all)
                    categoryFilter(all)
                    if isWide {
                        HStack(alignment: .top, spacing: DS.Spacing.xl) {
                            timeline(visible, total: all.count)
                            sideColumn(all).frame(width: 320)
                        }
                    } else {
                        timeline(visible, total: all.count)
                        sideColumn(all)
                    }
                }
            }
            .pageLayout()
        }
        .background(WidthReader(width: $width))
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { app.newReminder() } label: { Label("New Reminder", systemImage: "plus") }
                    .help("New Reminder (⌘N)")
            }
        }
        .onChange(of: reminders.count) { _, _ in
            if let filter, !all.contains(where: { $0.reminder.category == filter }) { self.filter = nil }
        }
    }

    // MARK: Sections

    private func header(_ all: [ReminderOccurrence]) -> some View {
        PageHeader(title: "\(greeting), \(displayName)",
                   eyebrow: now.formatted(.dateTime.weekday(.wide).month(.wide).day()),
                   subtitle: encouragement(all)) {
            Button { app.newReminder() } label: {
                Label("Add Reminder", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private func categoryFilter(_ all: [ReminderOccurrence]) -> some View {
        let counts = Dictionary(grouping: all, by: { $0.reminder.category }).mapValues(\.count)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.s) {
                FilterChip(title: String(localized: "All"), count: all.count, isSelected: filter == nil) {
                    withAnimation(.snappy) { filter = nil }
                }
                ForEach(ReminderCategory.allCases.filter { counts[$0] != nil }) { category in
                    FilterChip(title: category.title, symbol: category.symbolName, tint: category.color,
                               count: counts[category], isSelected: filter == category) {
                        withAnimation(.snappy) { filter = filter == category ? nil : category }
                    }
                }
            }
        }
    }

    private func timeline(_ visible: [ReminderOccurrence], total: Int) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Today's Schedule"),
                          subtitle: total == 0 ? String(localized: "Nothing scheduled") : String(localized: "\(visible.count) of \(total) shown")) {
                Toggle("Show completed", isOn: $showCompleted)
                    .toggleStyle(.checkbox)
                    .font(.caption)
            }
            if visible.isEmpty {
                InlineEmptyState(symbol: total == 0 ? "calendar.badge.plus" : "checkmark.circle",
                                 title: total == 0 ? String(localized: "No reminders today") : String(localized: "All clear"),
                                 message: total == 0 ? String(localized: "Reminders scheduled for today will appear here.")
                                                     : String(localized: "Everything matching this view is done."))
            } else {
                let nowIndex = visible.firstIndex { $0.date > now } ?? visible.count
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, occurrence in
                        if index == nowIndex { NowMarker(now: now) }
                        OccurrenceRow(occurrence: occurrence, now: now, isLast: index == visible.count - 1)
                    }
                    if nowIndex == visible.count { NowMarker(now: now) }
                }
            }
        }
        .cardStyle()
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func sideColumn(_ all: [ReminderOccurrence]) -> some View {
        VStack(spacing: DS.Spacing.xl) {
            UpNextCard(occurrences: all, now: now)
            TodayHabitsCard(day: now)
        }
    }

    // MARK: Copy

    private var displayName: String {
        let trimmed = userName.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return trimmed }
        return NSFullUserName().components(separatedBy: " ").first.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "there")
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: String(localized: "Good morning")
        case 12..<17: String(localized: "Good afternoon")
        case 17..<22: String(localized: "Good evening")
        default: String(localized: "Hello")
        }
    }

    private func encouragement(_ all: [ReminderOccurrence]) -> String {
        guard !all.isEmpty else { return String(localized: "Set up a few reminders to shape your day.") }
        let done = all.filter(\.isDone).count
        let remaining = all.filter { !$0.isResolved }.count
        if remaining == 0 { return String(localized: "Everything's done for today. Nicely handled.") }
        if done == 0 { return String(localized: "\(remaining) reminders lined up for today.") }
        return String(localized: "\(done) done, \(remaining) to go. Keep it steady.")
    }
}

/// Horizontal "now" line within the timeline.
private struct NowMarker: View {
    let now: Date

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Text(Formatters.time(now))
                .font(.dsTime)
                .foregroundStyle(.red)
                .frame(width: 64, alignment: .trailing)
            Circle().fill(.red).frame(width: 8, height: 8).frame(width: 12)
            Rectangle().fill(.red.opacity(0.6)).frame(height: 1)
        }
        .padding(.vertical, 2)
        .accessibilityLabel("Current time \(Formatters.time(now))")
    }
}

/// Progress ring plus completed / remaining / skipped tiles.
private struct TodaySummaryRow: View {
    let occurrences: [ReminderOccurrence]

    var body: some View {
        let completed = occurrences.filter(\.isDone).count
        let skipped = occurrences.filter(\.isSkipped).count
        let remaining = occurrences.count - completed - skipped
        let progress = occurrences.isEmpty ? 0 : Double(completed) / Double(occurrences.count)

        TileLayout(minTileWidth: 190) {
            HStack(spacing: DS.Spacing.l) {
                ZStack {
                    ProgressRing(progress: progress, lineWidth: 7)
                    Text(Formatters.percent(progress))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily progress").font(.dsCaption).foregroundStyle(.secondary)
                    Text("\(completed) of \(occurrences.count)").font(.dsTitle).monospacedDigit()
                    Text("completed").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .frame(maxHeight: .infinity, alignment: .leading)
            .cardStyle()

            StatTile(title: String(localized: "Completed"), value: Formatters.number(completed), caption: String(localized: "Great work"), symbol: "checkmark.circle.fill", tint: .green)
            StatTile(title: String(localized: "Remaining"), value: Formatters.number(remaining), caption: remaining == 0 ? String(localized: "All done") : String(localized: "Still ahead"),
                     symbol: "clock.fill", tint: .orange)
            StatTile(title: String(localized: "Skipped"), value: Formatters.number(skipped), caption: String(localized: "Today"), symbol: "forward.end.fill", tint: .secondary)
        }
    }
}

#Preview {
    TodayView()
        .previewEnvironment()
        .frame(width: 1_100, height: 800)
}
