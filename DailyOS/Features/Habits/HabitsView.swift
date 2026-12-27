import SwiftUI
import SwiftData

struct HabitsView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]) private var habits: [Habit]
    @State private var pendingDelete: Habit?
    @State private var showArchived = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            content(today: context.date)
        }
        .navigationTitle("Habits")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { app.newHabit() } label: { Label("New Habit", systemImage: "plus") }
                    .help("New Habit (⇧⌘N)")
            }
        }
        .confirmationDialog("Delete “\(pendingDelete?.name ?? "")”?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { habit in
            Button("Delete Habit", role: .destructive) { app.deleteHabit(habit) }
        } message: { _ in
            Text("This removes the habit and its entire history. Archive it instead to keep the history.")
        }
    }

    private func content(today: Date) -> some View {
        let active = habits.filter { !$0.isArchived }
        let archived = habits.filter(\.isArchived)
        let scheduledToday = active.filter { $0.progress().isScheduled(on: today) }
        let doneToday = scheduledToday.filter { $0.progress().isComplete(on: today) }.count

        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                PageHeader(title: String(localized: "Habits"),
                           subtitle: scheduledToday.isEmpty ? String(localized: "Small routines, repeated, become who you are.")
                                                            : String(localized: "\(doneToday) of \(scheduledToday.count) done today")) {
                    Button { app.newHabit() } label: { Label("New Habit", systemImage: "plus") }
                        .buttonStyle(.app(.primary, height: 34))
                }

                if active.isEmpty {
                    VStack(spacing: DS.Spacing.m) {
                        InlineEmptyState(symbol: "checkmark.circle.badge.questionmark", title: String(localized: "No habits yet"),
                                         message: String(localized: "Track routines like a morning walk, reading or meditation and build streaks over time."))
                        Button("Create Your First Habit") { app.newHabit() }
                            .buttonStyle(.app(.primary))
                    }
                    .cardStyle(padding: DS.Spacing.xl)
                } else {
                    WeekOverview(habits: active, today: today)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: DS.Spacing.l)], spacing: DS.Spacing.l) {
                        ForEach(active) { habit in
                            HabitCard(habit: habit, today: today, onDelete: { pendingDelete = habit })
                        }
                    }
                }

                if !archived.isEmpty {
                    DisclosureGroup(isExpanded: $showArchived) {
                        VStack(spacing: DS.Spacing.s) {
                            ForEach(archived) { habit in
                                HStack(spacing: DS.Spacing.m) {
                                    SymbolTile(symbol: habit.symbolName, tint: habit.color.color, size: 26)
                                        .saturation(0)
                                    Text(habit.name)
                                    Spacer()
                                    Button("Restore") { app.habitStore.setArchived(false, for: habit) }
                                    Button("Delete…", role: .destructive) { pendingDelete = habit }
                                }
                                .buttonStyle(.app(height: 28))
                            }
                        }
                        .padding(.top, DS.Spacing.s)
                    } label: {
                        Text("Archived (\(archived.count))").font(.dsHeadline)
                    }
                    .cardStyle()
                }
            }
            .pageLayout()
        }
    }
}

/// This week's overall habit completion, one ring per day.
private struct WeekOverview: View {
    let habits: [Habit]
    let today: Date

    var body: some View {
        let calendar = Calendar.current
        let days = calendar.days(startingAt: calendar.startOfWeek(for: today), count: 7)
        let progress = habits.map { $0.progress() }

        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "This Week"), subtitle: String(localized: "Share of scheduled habits completed each day"))
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let scheduled = progress.filter { $0.isScheduled(on: day) }
                    let ratio = scheduled.isEmpty ? 0 : scheduled.map { $0.ratio(on: day) }.reduce(0, +) / Double(scheduled.count)
                    let isToday = calendar.isDate(day, inSameDayAs: today)
                    let isFuture = day > today
                    VStack(spacing: DS.Spacing.s) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated)))
                            .font(.dsCaption)
                            .foregroundStyle(isToday ? Color.dsLink : Color.secondary)
                        ZStack {
                            ProgressRing(progress: isFuture ? 0 : ratio, lineWidth: 5, tint: ratio >= 1 ? .green : .dsChart)
                            Text(day.formatted(.dateTime.day()))
                                .font(.system(size: 12, weight: isToday ? .bold : .medium))
                                .monospacedDigit()
                        }
                        .frame(width: 40, height: 40)
                        .opacity(isFuture ? 0.4 : 1)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))): \(Formatters.percent(ratio))")
                }
            }
        }
        .cardStyle()
    }
}

#Preview {
    HabitsView()
        .previewEnvironment()
        .frame(width: 1_000, height: 760)
}
