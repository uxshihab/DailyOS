import SwiftUI
import SwiftData

struct UpNextCard: View {
    let occurrences: [ReminderOccurrence]
    let now: Date
    @Environment(AppModel.self) private var app

    var body: some View {
        let upcoming = Array(occurrences.filter { !$0.isResolved && ($0.date >= now || ($0.snoozedUntil ?? .distantPast) > now) }.prefix(4))
        let overdue = occurrences.filter { $0.isOverdue(now: now) }.count

        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Up Next"), subtitle: overdue > 0 ? String(localized: "\(overdue) overdue") : nil)
            if upcoming.isEmpty {
                InlineEmptyState(symbol: "checkmark.seal", title: String(localized: "You're all caught up"),
                                 message: String(localized: "Nothing else is scheduled for today."))
            } else {
                ForEach(upcoming) { occurrence in
                    HStack(spacing: DS.Spacing.m) {
                        CategoryIcon(category: occurrence.reminder.category, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(occurrence.reminder.title).font(.dsHeadline).lineLimit(1)
                            HStack(spacing: 4) {
                                Text("\(Formatters.time(occurrence.date)) · \(Formatters.relative(from: now, to: occurrence.snoozedUntil ?? occurrence.date))")
                                QuietMark(occurrence: occurrence)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if occurrence.canAct(at: now) {
                            CompletionButton(isDone: false, tint: occurrence.reminder.category.color) {
                                withAnimation(.snappy) { app.complete(occurrence.reminder, occurrence: occurrence.date) }
                            }
                        }
                    }
                    .contextMenu { OccurrenceMenuItems(occurrence: occurrence, now: now) }
                }
            }
        }
        .cardStyle()
    }
}

struct TodayHabitsCard: View {
    let day: Date
    @Environment(AppModel.self) private var app
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]) private var habits: [Habit]

    var body: some View {
        let todays = habits.filter { !$0.isArchived && $0.progress().isScheduled(on: day) }

        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Habits"), subtitle: todays.isEmpty ? nil : String(localized: "\(todays.filter { $0.progress().isComplete(on: day) }.count) of \(todays.count) done")) {
                Button("View All") { app.selection = .habits }
                    .buttonStyle(.link)
                    .font(.caption)
            }
            if todays.isEmpty {
                InlineEmptyState(symbol: "checkmark.circle", title: String(localized: "No habits for today"),
                                 message: String(localized: "Build routines you want to keep."))
                Button("New Habit") { app.newHabit() }
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(todays) { habit in
                    HabitQuickRow(habit: habit, day: day)
                }
            }
        }
        .cardStyle()
    }
}

private struct HabitQuickRow: View {
    let habit: Habit
    let day: Date
    @Environment(AppModel.self) private var app

    var body: some View {
        let progress = habit.progress()
        let count = progress.count(on: day)
        let isComplete = progress.isComplete(on: day)

        HStack(spacing: DS.Spacing.m) {
            SymbolTile(symbol: habit.symbolName, tint: habit.color.color, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(habit.name).font(.dsHeadline).lineLimit(1)
                Text(habit.targetCount > 1 ? String(localized: "\(count) of \(habit.targetCount) \(habit.unitLabel)") : (isComplete ? String(localized: "Done") : String(localized: "Not yet")))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            if habit.targetCount > 1 && !isComplete {
                Button { app.habitStore.increment(habit, on: day) } label: { Image(systemName: "plus") }
                    .buttonStyle(.icon)
                    .help("Add one")
                    .accessibilityLabel("Add one to \(habit.name)")
            }
            CompletionButton(isDone: isComplete, tint: habit.color.color) {
                withAnimation(.snappy) { app.habitStore.toggle(habit, on: day) }
            }
        }
    }
}

/// Shown when there are no reminders yet.
struct TodayOnboardingCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Welcome to DailyOS").font(.dsTitle)
                Text("Gentle reminders for water, movement, meals, rest and focus. Start with a recommended set or build your own.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button { app.addRecommendedReminders() } label: {
                    Label("Add Recommended Reminders", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                Button("Create Your Own") { app.newReminder() }
            }
            Divider()
            Text("Or explore a category").font(.dsCaption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: DS.Spacing.m)], spacing: DS.Spacing.m) {
                ForEach(ReminderCategory.allCases) { category in
                    Button { app.selection = .category(category) } label: {
                        HStack(spacing: DS.Spacing.m) {
                            CategoryIcon(category: category, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(category.title).font(.dsHeadline)
                                Text("\(category.templates.count) templates").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(DS.Spacing.s)
                        .hoverHighlight()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle(padding: DS.Spacing.xl)
    }
}
