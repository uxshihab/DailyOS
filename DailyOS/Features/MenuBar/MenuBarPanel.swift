import SwiftUI
import SwiftData

/// The companion panel that opens from the menu bar: today's progress, the reminder that
/// needs attention now, the rest of the day, and quick habit check-ins.
struct MenuBarPanel: View {
    static let width: CGFloat = 340

    var body: some View {
        TimelineView(.everyMinute) { context in
            MenuBarPanelContent(now: context.date)
        }
        .frame(width: Self.width)
    }
}

private struct MenuBarPanelContent: View {
    let now: Date

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]) private var habits: [Habit]

    private let maxLaterRows = 4
    private let maxHabits = 4

    init(now: Date) {
        self.now = now
        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.endOfDay(for: start)
        _logs = Query(filter: #Predicate<ReminderLog> { $0.occurrenceDate >= start && $0.occurrenceDate < end })
    }

    var body: some View {
        let all = OccurrenceBuilder.occurrences(on: now, reminders: reminders, logs: logs)
        let status = MenuBarStatus(states: all.map(\.state), now: now)
        let open = all.filter { !$0.isResolved }
        let overdue = open.filter { $0.isOverdue(now: now) }
        let upcoming = open.filter { !$0.isOverdue(now: now) }.sorted { $0.state.dueDate < $1.state.dueDate }
        let queue = overdue + upcoming
        let focus = queue.first
        let later = Array(queue.dropFirst())
        let todaysHabits = habits.filter { !$0.isArchived && $0.progress().isScheduled(on: now) }

        VStack(spacing: 0) {
            header(status)
            Divider()
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                NotificationHealthCard(notifications: app.notifications, style: .compact, blockingOnly: true)
                if reminders.isEmpty {
                    welcome
                } else if let focus {
                    FocusCard(occurrence: focus, now: now)
                } else {
                    allClear(status)
                }
                if !later.isEmpty { laterSection(later) }
                if !todaysHabits.isEmpty { habitsSection(todaysHabits) }
            }
            .padding(DS.Spacing.l)
            .animation(.snappy, value: queue.map(\.id))
            Divider()
            footer
        }
    }

    // MARK: Sections

    private func header(_ status: MenuBarStatus) -> some View {
        HStack(spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(summary(status))
                    .font(.headline)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if status.overdue > 0 {
                    Label("\(status.overdue) overdue", systemImage: "exclamationmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                }
                PresenceStatusLine()
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            ZStack {
                ProgressRing(progress: status.progress, lineWidth: 4)
                Text(Formatters.percent(status.progress))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 40, height: 40)
            .opacity(status.total == 0 ? 0.4 : 1)
        }
        .padding(.horizontal, DS.Spacing.l)
        .padding(.vertical, DS.Spacing.m)
        .accessibilityElement(children: .combine)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("Welcome to DailyOS").font(.headline)
            Text("Add a starter set of reminders for water, breaks, posture and rest, or create your own.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button { app.addRecommendedReminders() } label: {
                    Label("Add Recommended", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                Button("Create Your Own") {
                    app.showMainWindow()
                    app.newReminder()
                }
            }
            .controlSize(.small)
            .padding(.top, DS.Spacing.xs)
        }
    }

    private func allClear(_ status: MenuBarStatus) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: status.total == 0 ? "calendar" : "checkmark.seal.fill")
                .font(.system(size: 26))
                .foregroundStyle(status.total == 0 ? Color.secondary : Color.green)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.total == 0 ? "Nothing scheduled today" : "All done for today")
                    .font(.headline)
                Text(status.total == 0 ? "Enjoy the free day." : "\(status.completed) of \(status.total) reminders completed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.m)
        .background(Color.dsSubtleFill, in: RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous))
    }

    private func laterSection(_ later: [ReminderOccurrence]) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            PanelSectionTitle(title: "Later Today")
            ForEach(later.prefix(maxLaterRows)) { occurrence in
                LaterRow(occurrence: occurrence, now: now)
            }
            if later.count > maxLaterRows {
                Button("\(later.count - maxLaterRows) more today") { app.showMainWindow(selecting: .today) }
                    .buttonStyle(.link)
                    .font(.caption)
                    .padding(.leading, 34)
            }
        }
    }

    private func habitsSection(_ todays: [Habit]) -> some View {
        let done = todays.filter { $0.progress().isComplete(on: now) }.count
        return VStack(alignment: .leading, spacing: DS.Spacing.s) {
            PanelSectionTitle(title: "Habits", detail: "\(done) of \(todays.count)")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Spacing.s), GridItem(.flexible())], spacing: DS.Spacing.s) {
                ForEach(todays.prefix(maxHabits)) { habit in
                    HabitChip(habit: habit, day: now)
                }
            }
            if todays.count > maxHabits {
                Button("\(todays.count - maxHabits) more habits") { app.showMainWindow(selecting: .habits) }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: DS.Spacing.m) {
            Button {
                app.showMainWindow()
                app.newReminder()
            } label: {
                Label("New Reminder", systemImage: "plus")
            }
            Spacer()
            Button("Open DailyOS") { app.showMainWindow() }
            Menu {
                Button("Settings…") { app.showMainWindow(selecting: .settings) }
                Divider()
                Button("Quit DailyOS") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Settings and Quit")
            .accessibilityLabel("More")
        }
        .buttonStyle(.borderless)
        .font(.callout)
        .padding(.horizontal, DS.Spacing.l)
        .padding(.vertical, DS.Spacing.m)
    }

    private func summary(_ status: MenuBarStatus) -> String {
        if status.total == 0 { return "No reminders today" }
        if status.isAllDone { return "All \(status.total) done" }
        return "\(status.completed) of \(status.total) done"
    }
}

private struct PanelSectionTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            Spacer()
            if let detail {
                Text(detail).font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
            }
        }
    }
}

/// The reminder that needs attention now, with Done, Snooze and Skip.
private struct FocusCard: View {
    let occurrence: ReminderOccurrence
    let now: Date
    @Environment(AppModel.self) private var app

    var body: some View {
        let reminder = occurrence.reminder
        let tint = reminder.category.color
        let isOverdue = occurrence.isOverdue(now: now)

        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .top, spacing: DS.Spacing.m) {
                CategoryIcon(category: reminder.category, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isOverdue ? "OVERDUE" : "UP NEXT")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(isOverdue ? Color.orange : Color.secondary)
                    Text(reminder.title)
                        .font(.headline)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(timing(isOverdue: isOverdue))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: DS.Spacing.s) {
                Button {
                    withAnimation(.snappy) { app.complete(reminder, occurrence: occurrence.date) }
                } label: {
                    Label("Done", systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
                .keyboardShortcut(.defaultAction)

                Menu {
                    ForEach(ReminderDraft.snoozeOptions, id: \.self) { minutes in
                        Button(Formatters.duration(minutes: minutes)) {
                            app.snooze(reminder, occurrence: occurrence.date, minutes: minutes)
                        }
                    }
                } label: {
                    Label("Snooze", systemImage: "zzz")
                } primaryAction: {
                    app.snooze(reminder, occurrence: occurrence.date)
                }
                .fixedSize()
                .help("Snooze for \(Formatters.duration(minutes: reminder.snoozeMinutes)); click the arrow for other durations")

                Button("Skip") {
                    withAnimation(.snappy) { app.skip(reminder, occurrence: occurrence.date) }
                }
            }
            .controlSize(.regular)
        }
        .padding(DS.Spacing.m)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous).strokeBorder(tint.opacity(0.2)))
        .contextMenu { OccurrenceMenuItems(occurrence: occurrence) }
    }

    private func timing(isOverdue: Bool) -> String {
        if let snoozedUntil = occurrence.snoozedUntil, snoozedUntil > now {
            return "Snoozed until \(Formatters.time(snoozedUntil))"
        }
        let due = occurrence.snoozedUntil ?? occurrence.date
        return "\(Formatters.time(occurrence.date)) · \(Formatters.relative(from: now, to: due))"
    }
}

private struct LaterRow: View {
    let occurrence: ReminderOccurrence
    let now: Date
    @Environment(AppModel.self) private var app
    @State private var isHovering = false

    var body: some View {
        let reminder = occurrence.reminder
        let isOverdue = occurrence.isOverdue(now: now)

        HStack(spacing: DS.Spacing.s) {
            CategoryIcon(category: reminder.category, size: 24)
            Text(reminder.title)
                .font(.callout)
                .lineLimit(1)
            Spacer(minLength: DS.Spacing.s)
            Text(Formatters.time(occurrence.state.dueDate))
                .font(.caption.monospacedDigit())
                .foregroundStyle(isOverdue ? Color.orange : Color.secondary)
            CompletionButton(isDone: false, tint: reminder.category.color) {
                withAnimation(.snappy) { app.complete(reminder, occurrence: occurrence.date) }
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, DS.Spacing.xs)
        .background(isHovering ? Color.dsSubtleFill : Color.clear,
                    in: RoundedRectangle(cornerRadius: DS.Radius.s, style: .continuous))
        .onHover { isHovering = $0 }
        .contextMenu { OccurrenceMenuItems(occurrence: occurrence) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(reminder.title), \(Formatters.time(occurrence.state.dueDate))\(isOverdue ? ", overdue" : "")")
        .accessibilityAction(named: "Mark as Done") { app.complete(reminder, occurrence: occurrence.date) }
    }
}

/// A habit check-in: click to add one (counted habits) or to toggle done.
private struct HabitChip: View {
    let habit: Habit
    let day: Date
    @Environment(AppModel.self) private var app
    @State private var isHovering = false

    var body: some View {
        let progress = habit.progress()
        let count = progress.count(on: day)
        let isComplete = progress.isComplete(on: day)
        let tint = habit.color.color

        Button {
            withAnimation(.snappy) {
                if habit.targetCount > 1 && !isComplete {
                    app.habitStore.increment(habit, on: day)
                } else {
                    app.habitStore.toggle(habit, on: day)
                }
            }
        } label: {
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: habit.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isComplete ? Color.white : tint)
                    .frame(width: 22, height: 22)
                    .background(isComplete ? tint : tint.opacity(0.15), in: Circle())
                Text(habit.name)
                    .font(.caption)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isComplete {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(tint)
                } else if habit.targetCount > 1 {
                    Text("\(count)/\(habit.targetCount)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, DS.Spacing.s)
            .padding(.vertical, 6)
            .background(isHovering ? Color.primary.opacity(0.09) : Color.dsSubtleFill,
                        in: RoundedRectangle(cornerRadius: DS.Radius.s, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(habit.targetCount > 1 && !isComplete ? "Add one \(habit.unitLabel)" : (isComplete ? "Mark as not done" : "Mark as done"))
        .contextMenu {
            if count > 0 {
                Button("Remove One") { app.habitStore.decrement(habit, on: day) }
            }
            Button("Open Habits") { app.showMainWindow(selecting: .habits) }
        }
        .accessibilityLabel("\(habit.name), \(isComplete ? "done" : "\(count) of \(habit.targetCount)")")
    }
}

#Preview {
    MenuBarPanel()
        .previewEnvironment()
}
