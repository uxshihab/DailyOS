import SwiftUI
import SwiftData
import Charts

enum InsightsRange: Int, CaseIterable, Identifiable {
    case week = 7
    case month = 30

    var id: Int { rawValue }
    var title: String { self == .week ? String(localized: "7 Days") : String(localized: "30 Days") }
}

struct InsightsView: View {
    @State private var range: InsightsRange = .week

    var body: some View {
        InsightsContent(range: $range, now: Date())
            .navigationTitle("Report")
    }
}

private struct InsightsContent: View {
    @Environment(AppModel.self) private var app
    @Binding var range: InsightsRange
    let now: Date

    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]) private var habits: [Habit]
    @State private var width: CGFloat = 1_000

    init(range: Binding<InsightsRange>, now: Date) {
        _range = range
        self.now = now
        // Enough history for the 8-week consistency chart.
        let start = Calendar.current.date(byAdding: .day, value: -60, to: Calendar.current.startOfDay(for: now)) ?? now
        _logs = Query(filter: #Predicate<ReminderLog> { $0.occurrenceDate >= start })
    }

    var body: some View {
        let calculator = InsightsCalculator(reminders: reminders.map(\.snapshot), logs: logs.map(\.snapshot))
        let days = range.rawValue
        let daily = calculator.dailySummaries(days: days, endingOn: now)
        let outcomes = calculator.outcomes(days: days, now: now)
        let categories = calculator.categoryPerformance(days: days, endingOn: now)
        let weeks = calculator.weeklyConsistency(weeks: 8, endingOn: now)
        let average = calculator.averageRate(days: days, endingOn: now)
        let activeHabits = habits.filter { !$0.isArchived }
        let bestStreak = activeHabits.map { $0.progress().currentStreak(asOf: now) }.max() ?? 0
        let isWide = width >= DS.wideLayoutWidth

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                PageHeader(title: String(localized: "Report"), subtitle: String(localized: "How your days have been going.")) {
                    Picker("Range", selection: $range) {
                        ForEach(InsightsRange.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
                }

                if reminders.isEmpty && logs.isEmpty && activeHabits.isEmpty {
                    InlineEmptyState(symbol: "chart.bar.xaxis", title: String(localized: "Nothing to report yet"),
                                     message: String(localized: "Add reminders or habits and complete them — your trends will appear here."))
                        .cardStyle(padding: DS.Spacing.xl)
                } else {
                    TileLayout {
                        StatTile(title: String(localized: "Avg. completion"), value: Formatters.percent(average), caption: String(localized: "Last \(days) days"),
                                 symbol: "gauge.with.dots.needle.67percent", tint: .accentColor)
                        StatTile(title: String(localized: "Completed"), value: Formatters.number(outcomes.completed), caption: String(localized: "Reminders done"),
                                 symbol: "checkmark.circle.fill", tint: .green)
                        StatTile(title: String(localized: "Skipped"), value: Formatters.number(outcomes.skipped), caption: String(localized: "\(outcomes.missed) left blank"),
                                 symbol: "forward.end.fill", tint: .orange)
                        StatTile(title: String(localized: "Best active streak"), value: Formatters.number(bestStreak), caption: bestStreak == 1 ? String(localized: "day") : String(localized: "days"),
                                 symbol: "flame.fill", tint: .red)
                    }

                    let week = app.weeklySummary(now: now)
                    if !week.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Spacing.m) {
                            SectionHeader(title: String(localized: "Your Week"), subtitle: String(localized: "The last 7 days"))
                            WeeklySummaryContent(summary: week)
                        }
                        .cardStyle()
                    }

                    DailyCompletionChart(summaries: daily, average: average, range: range)

                    if isWide {
                        HStack(alignment: .top, spacing: DS.Spacing.l) {
                            OutcomeChart(outcomes: outcomes)
                            FriendChart(stats: categories)
                        }
                    } else {
                        OutcomeChart(outcomes: outcomes)
                        FriendChart(stats: categories)
                    }

                    ConsistencyChart(weeks: weeks)
                    HabitStreaksCard(habits: activeHabits, now: now)
                }
            }
            .pageLayout()
        }
        .background(WidthReader(width: $width))
    }
}

private struct DailyCompletionChart: View {
    let summaries: [DaySummary]
    let average: Double
    let range: InsightsRange

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Daily Completion"), subtitle: String(localized: "Share of scheduled reminders completed each day"))
            Chart {
                ForEach(summaries) { summary in
                    BarMark(x: .value("Day", summary.day, unit: .day),
                            y: .value("Completion", summary.rate * 100))
                        .foregroundStyle(summary.rate >= 0.8 ? Color.green : Color.accentColor)
                        .cornerRadius(3)
                        .accessibilityLabel(summary.day.formatted(date: .complete, time: .omitted))
                        .accessibilityValue("\(Formatters.percent(summary.rate)) completed")
                }
                if average > 0 {
                    RuleMark(y: .value("Average", average * 100))
                        .accessibilityLabel("Average")
                        .accessibilityValue(Formatters.percent(average))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.secondary)
                        .annotation(position: .top, alignment: .leading) {
                            Text("Avg \(Formatters.percent(average))").font(.caption2).foregroundStyle(.secondary)
                        }
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0.0, 50.0, 100.0]) { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(Formatters.percent(v / 100)) } }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: range == .week ? 1 : 5)) { _ in
                    AxisValueLabel(format: range == .week ? Date.FormatStyle().weekday(.abbreviated) : Date.FormatStyle().month(.abbreviated).day())
                }
            }
            .frame(height: 200)
        }
        .cardStyle()
    }
}

private struct OutcomeChart: View {
    let outcomes: OutcomeTotals

    private var slices: [(name: String, value: Int, color: Color)] {
        [(String(localized: "Completed"), outcomes.completed, .green), (String(localized: "Skipped"), outcomes.skipped, .orange), (String(localized: "Left blank"), outcomes.missed, .gray)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Answers"), subtitle: String(localized: "Past reminders in this range"))
            if outcomes.total == 0 {
                InlineEmptyState(symbol: "chart.pie", title: String(localized: "No activity yet"))
            } else {
                HStack(spacing: DS.Spacing.xl) {
                    Chart(slices, id: \.name) { slice in
                        SectorMark(angle: .value("Count", slice.value), innerRadius: .ratio(0.64), angularInset: 1.5)
                            .foregroundStyle(slice.color)
                            .cornerRadius(3)
                    }
                    .frame(width: 150, height: 150)
                    .overlay {
                        VStack(spacing: 0) {
                            Text(Formatters.percent(Double(outcomes.completed) / Double(max(outcomes.total, 1))))
                                .font(.system(size: 20, weight: .semibold, design: .rounded))
                            Text("done").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        ForEach(slices, id: \.name) { slice in
                            HStack(spacing: DS.Spacing.s) {
                                Circle().fill(slice.color).frame(width: 8, height: 8)
                                Text(slice.name)
                                Spacer()
                                Text("\(slice.value)").monospacedDigit().foregroundStyle(.secondary)
                            }
                            .font(.callout)
                        }
                    }
                }
            }
        }
        .cardStyle()
    }
}

/// How much of what each friend brought was done.
private struct FriendChart: View {
    let stats: [CategoryPerformance]

    var body: some View {
        let friends = Friend.allCases.compactMap { friend -> (friend: Friend, rate: Double)? in
            let mine = stats.filter { Friend($0.category) == friend }
            let scheduled = mine.reduce(0) { $0 + $1.scheduled }
            guard scheduled > 0 else { return nil }
            return (friend, Double(mine.reduce(0) { $0 + $1.completed }) / Double(scheduled))
        }
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "By kind"), subtitle: String(localized: "How much of each was done"))
            if friends.isEmpty { InlineEmptyState(symbol: "square.grid.2x2", title: String(localized: "No scheduled reminders")) }
            ForEach(friends, id: \.friend) { row in
                HStack(spacing: 9) {
                    FriendIcon(friend: row.friend, cell: 1.5).frame(width: 24)
                    Text(row.friend.title).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).frame(width: 70, alignment: .leading)
                    GeometryReader { space in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.dsSubtleFill)
                            Capsule().fill(Color(pixel: Sprite.of(row.friend).body)).frame(width: max(space.size.width * min(row.rate, 1), 4))
                        }
                    }
                    .frame(height: 9)
                    Text(Formatters.percent(row.rate)).font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 38, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .cardStyle()
    }
}

private struct ConsistencyChart: View {
    let weeks: [WeekConsistency]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Weekly Consistency"), subtitle: String(localized: "Average daily completion over the last 8 weeks"))
            Chart(weeks) { week in
                AreaMark(x: .value("Week", week.weekStart, unit: .weekOfYear), y: .value("Completion", week.rate * 100))
                    .foregroundStyle(Color.accentColor.opacity(0.12))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Week", week.weekStart, unit: .weekOfYear), y: .value("Completion", week.rate * 100))
                    .foregroundStyle(Color.accentColor)
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                PointMark(x: .value("Week", week.weekStart, unit: .weekOfYear), y: .value("Completion", week.rate * 100))
                    .foregroundStyle(Color.accentColor)
                    .symbolSize(30)
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0.0, 50.0, 100.0]) { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(Formatters.percent(v / 100)) } }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear)) { _ in
                    AxisValueLabel(format: Date.FormatStyle().month(.abbreviated).day())
                }
            }
            .frame(height: 180)
        }
        .cardStyle()
    }
}

private struct HabitStreaksCard: View {
    let habits: [Habit]
    let now: Date

    var body: some View {
        let rows = habits.map { habit -> (habit: Habit, current: Int, best: Int, rate: Double) in
            let progress = habit.progress()
            return (habit, progress.currentStreak(asOf: now), progress.longestStreak(through: now),
                    progress.completionRate(days: 30, endingOn: now))
        }
        let maxStreak = max(rows.map(\.best).max() ?? 1, 1)

        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Habit Streaks"), subtitle: String(localized: "Current streak against personal best"))
            if rows.isEmpty {
                InlineEmptyState(symbol: "flame", title: String(localized: "No habits yet"))
            } else {
                ForEach(rows, id: \.habit.uuid) { row in
                    HStack(spacing: DS.Spacing.m) {
                        SymbolTile(symbol: row.habit.symbolName, tint: row.habit.color.color, size: 28)
                        Text(row.habit.name).font(.dsHeadline).frame(width: 160, alignment: .leading).lineLimit(1)
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(row.habit.color.color.opacity(0.12))
                                    .frame(width: proxy.size.width * CGFloat(row.best) / CGFloat(maxStreak))
                                Capsule().fill(row.habit.color.color)
                                    .frame(width: max(6, proxy.size.width * CGFloat(row.current) / CGFloat(maxStreak)))
                                    .opacity(row.current > 0 ? 1 : 0)
                            }
                        }
                        .frame(height: 8)
                        Text("\(row.current) / \(row.best) days")
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            .frame(width: 84, alignment: .trailing)
                        Text(Formatters.percent(row.rate))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                            .help("Completion over the last 30 days")
                    }
                }
            }
        }
        .cardStyle()
    }
}

#Preview {
    InsightsView()
        .previewEnvironment()
        .frame(width: 1_100, height: 900)
}
