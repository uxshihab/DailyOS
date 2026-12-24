import SwiftUI
import SwiftData

/// The companion panel that opens from the menu bar: today's progress, how long until the
/// next reminder, the rest of the day, and quick habit check-ins.
struct MenuBarPanel: View {
    static let width: CGFloat = 360

    var body: some View {
        TimelineView(.everyMinute) { context in
            MenuBarPanelContent(now: context.date)
        }
        .frame(width: Self.width)
        // On a short screen the middle scrolls, so the header and footer always show.
        .frame(maxHeight: (NSScreen.main?.visibleFrame.height ?? 800) - 30)
    }
}

private struct MenuBarPanelContent: View {
    let now: Date

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]) private var habits: [Habit]

    private var quietHours = QuietHoursSetting()

    private let maxLaterRows = 3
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
        let queue = all.filter { !$0.isResolved && $0.state.dueDate > now }.sorted { $0.state.dueDate < $1.state.dueDate }
        // The next one to pop up; those in quiet hours are only listed.
        let next = queue.first { !$0.isSilenced(by: quietHours.value) } ?? queue.first
        let later = queue.filter { $0.id != next?.id }
        let todaysHabits = habits.filter { !$0.isArchived && $0.progress().isScheduled(on: now) }

        let sections = VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            PausedCard(now: now)
            NotificationHealthCard(notifications: app.notifications, style: .compact, blockingOnly: true)
            if reminders.isEmpty {
                welcome
            } else if let next {
                NextCard(occurrence: next, now: now, isSilenced: next.isSilenced(by: quietHours.value))
            } else {
                allClear(status)
            }
            if !later.isEmpty { laterSection(later) }
            if !todaysHabits.isEmpty { habitsSection(todaysHabits) }
        }
        .padding(.horizontal, DS.Spacing.l)
        .padding(.top, DS.Spacing.xxs)
        .padding(.bottom, DS.Spacing.l)
        .animation(.snappy, value: queue.map(\.id))

        VStack(spacing: 0) {
            header(status)
            ViewThatFits(in: .vertical) {
                sections
                ScrollView { sections }
            }
            footer
        }
    }

    // MARK: Sections

    private func header(_ status: MenuBarStatus) -> some View {
        HStack(spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: 3) {
                Text(summary(status))
                    .font(.system(size: 20, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                // The paused card below says it instead.
                if !app.isPaused {
                    PresenceStatusLine()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            ZStack {
                ProgressRing(progress: status.progress, lineWidth: 5, tint: .dsBrand)
                Text(Formatters.percent(status.progress))
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
            }
            .frame(width: 48, height: 48)
            .opacity(status.total == 0 ? 0.4 : 1)
        }
        .padding(.horizontal, DS.Spacing.xl)
        .padding(.top, 18)
        .padding(.bottom, 14)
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
                .buttonStyle(.popup(.primary))
                Button("Create Your Own") {
                    app.showMainWindow()
                    app.newReminder()
                }
                .buttonStyle(.popup(.quiet))
            }
            .padding(.top, DS.Spacing.xs)
        }
    }

    /// Nothing more to come: a free day, everything done, or a day that ended with some missed.
    private func allClear(_ status: MenuBarStatus) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: status.total == 0 ? "calendar" : (status.isAllDone ? "checkmark.seal.fill" : "moon.stars.fill"))
                .font(.system(size: 26))
                .foregroundStyle(status.isAllDone ? Color.green : Color.secondary)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.total == 0 ? String(localized: "Nothing scheduled today")
                     : (status.isAllDone ? String(localized: "All done for today") : String(localized: "No more reminders today")))
                    .font(.headline)
                Text(status.total == 0 ? String(localized: "Enjoy the free day.") : String(localized: "\(status.completed) of \(status.total) reminders completed."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.l)
        .padding(.bottom, DS.Spacing.s)
        .glowCard(status.isAllDone ? .success : .brand)
    }

    private func laterSection(_ later: [ReminderOccurrence]) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            PanelSectionTitle(title: String(localized: "Later today"))
            VStack(spacing: 0) {
                ForEach(later.prefix(maxLaterRows)) { occurrence in
                    LaterRow(occurrence: occurrence, now: now)
                }
            }
            // Lines the icons up with the title; the hover highlight extends past them.
            .padding(.horizontal, -DS.Spacing.xs)
            if later.count > maxLaterRows {
                Button("\(later.count - maxLaterRows) more today") { app.showMainWindow(selecting: .today) }
                    .buttonStyle(MoreButtonStyle())
            }
        }
    }

    private func habitsSection(_ todays: [Habit]) -> some View {
        let done = todays.filter { $0.progress().isComplete(on: now) }.count
        return VStack(alignment: .leading, spacing: DS.Spacing.s) {
            PanelSectionTitle(title: String(localized: "Habits"), detail: String(localized: "\(done) of \(todays.count)"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Spacing.s), GridItem(.flexible())], spacing: DS.Spacing.s) {
                ForEach(todays.prefix(maxHabits)) { habit in
                    HabitChip(habit: habit, day: now)
                }
            }
            if todays.count > maxHabits {
                Button("\(todays.count - maxHabits) more habits") { app.showMainWindow(selecting: .habits) }
                    .buttonStyle(MoreButtonStyle())
            }
        }
    }

    private var footer: some View {
        HStack(spacing: DS.Spacing.xs) {
            Button {
                app.showMainWindow()
                app.newReminder()
            } label: {
                Label("New Reminder", systemImage: "plus")
            }
            .buttonStyle(.popup(.quiet, height: 28))
            Spacer()
            Button("Open DailyOS") { app.showMainWindow() }
                .buttonStyle(.popup(.quiet, height: 28))
            Menu { PauseMenuItems() } label: {
                Image(systemName: app.isPaused ? "play.circle" : "pause.circle")
            }
            .menuStyle(.button)
            .buttonStyle(.glassIcon)
            .foregroundStyle(app.isPaused ? Color.dsBrand : Color.secondary)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(app.isPaused ? String(localized: "Reminders are paused") : String(localized: "Pause reminders"))
            .accessibilityLabel(app.isPaused ? String(localized: "Reminders are paused") : String(localized: "Pause reminders"))
            Menu {
                Button("Settings…") { app.showMainWindow(selecting: .settings) }
                Divider()
                Button("Quit DailyOS") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.button)
            .buttonStyle(.glassIcon)
            .foregroundStyle(.secondary)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Settings and Quit")
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, DS.Spacing.s)
        .background(Color.primary.opacity(0.03))
    }

    private func summary(_ status: MenuBarStatus) -> String {
        if status.total == 0 { return String(localized: "No reminders today") }
        if status.isAllDone { return String(localized: "All \(status.total) done") }
        return String(localized: "\(status.completed) of \(status.total) done")
    }
}

private struct PanelSectionTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let detail {
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

/// "20 more today": quiet text that brightens on hover.
private struct MoreButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.dsBrand)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
    }
}

/// The next reminder and how long until it. Done, Snooze and Skip come with its popup, when
/// it's due; only one that was due before and is snoozed has them here.
private struct NextCard: View {
    let occurrence: ReminderOccurrence
    let now: Date
    let isSilenced: Bool
    @Environment(AppModel.self) private var app

    var body: some View {
        let reminder = occurrence.reminder

        VStack(alignment: .leading, spacing: 14) {
            // Side by side when there's room; a long title or time goes one above the other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.m) {
                    CategoryIcon(category: reminder.category, size: 44)
                    HStack(spacing: DS.Spacing.xs) {
                        title(lines: 1)
                        Spacer(minLength: 0)
                        countdown
                    }
                }
                HStack(spacing: DS.Spacing.m) {
                    CategoryIcon(category: reminder.category, size: 44)
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        title(lines: 2)
                        countdown
                    }
                    Spacer(minLength: 0)
                }
            }
            if occurrence.canAct(at: now) {
                ReminderActionRow(snoozeMinutes: reminder.snoozeMinutes, doneIsDefault: true) {
                    withAnimation(.snappy) { app.complete(reminder, occurrence: occurrence.date) }
                } onSnooze: { minutes in
                    app.snooze(reminder, occurrence: occurrence.date, minutes: minutes)
                } onSkip: {
                    withAnimation(.snappy) { app.skip(reminder, occurrence: occurrence.date) }
                }
            }
        }
        .padding(14)
        // Softer without buttons at the bottom, where the text would sit in the brightest part.
        .glowCard(reminder.category.glow, intensity: occurrence.canAct(at: now) ? 1 : 0.5)
        .contextMenu { OccurrenceMenuItems(occurrence: occurrence, now: now) }
    }

    private func title(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(occurrence.reminder.title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(lines)
                .fixedSize(horizontal: false, vertical: true)
            Text(timing)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder private var countdown: some View {
        if isSilenced {
            Label("Quiet hours", systemImage: "moon.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .fixedSize()
        } else {
            Text(Formatters.countdown(from: now, to: occurrence.state.dueDate))
                .font(.system(size: 17, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .fixedSize()
        }
    }

    private var timing: String {
        let time = Formatters.time(occurrence.state.dueDate)
        return occurrence.snoozedUntil == nil ? String(localized: "Up next · \(time)") : String(localized: "Snoozed until \(time)")
    }
}

private struct LaterRow: View {
    let occurrence: ReminderOccurrence
    let now: Date
    @State private var isHovering = false

    var body: some View {
        let reminder = occurrence.reminder

        HStack(spacing: DS.Spacing.s) {
            CategoryIcon(category: reminder.category, size: 28)
            Text(reminder.title)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer(minLength: DS.Spacing.s)
            QuietMark(occurrence: occurrence)
            Text(Formatters.time(occurrence.state.dueDate))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, DS.Spacing.xs)
        .background(isHovering ? Color.dsSubtleFill : Color.clear,
                    in: RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous))
        .onHover { isHovering = $0 }
        .contextMenu { OccurrenceMenuItems(occurrence: occurrence, now: now) }
        .accessibilityElement(children: .combine)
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
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isComplete {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(tint)
                } else if habit.targetCount > 1 {
                    Text("\(count)/\(habit.targetCount)").font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(isHovering ? Color.primary.opacity(0.06) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .background(Color.dsCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.dsCardBorder))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(habit.targetCount > 1 && !isComplete ? String(localized: "Add one \(habit.unitLabel)") : (isComplete ? String(localized: "Mark as not done") : String(localized: "Mark as done")))
        .contextMenu {
            if count > 0 {
                Button("Remove One") { app.habitStore.decrement(habit, on: day) }
            }
            Button("Open Habits") { app.showMainWindow(selecting: .habits) }
        }
        .accessibilityLabel("\(habit.name), \(isComplete ? String(localized: "done") : String(localized: "\(count) of \(habit.targetCount)"))")
    }
}

#Preview {
    MenuBarPanel()
        .previewEnvironment()
}
