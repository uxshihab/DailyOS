import AppIntents
import SwiftUI
import WidgetKit

// Widget layouts, shared so DailyOS can also draw them (for its Debug snapshots). The
// widget extension adds the container background and tap link; the system adds margins.

// MARK: Today

struct TodayWidgetContent: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    let family: WidgetFamily

    var body: some View {
        if let snapshot {
            if !snapshot.hasReminders {
                WidgetMessage(symbol: "bell.badge", title: String(localized: "No reminders yet"),
                              detail: family == .systemSmall ? String(localized: "Add some in DailyOS") : String(localized: "Open DailyOS to add recommended reminders or your own."))
            } else {
                let day = snapshot.day(at: date)
                switch family {
                case .systemSmall: TodaySmall(day: day, now: date)
                case .systemMedium: TodayMedium(day: day, now: date)
                default: TodayLarge(day: day, habits: snapshot.habits(at: date), now: date)
                }
            }
        } else {
            WidgetMessage(symbol: "sun.max", title: "DailyOS",
                          detail: WidgetStore.unavailableReason ?? String(localized: "Open DailyOS once to set up this widget."))
        }
    }
}

private struct TodaySmall: View {
    let day: WidgetSnapshot.Day
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                WidgetRing(progress: day.progress, isDone: day.isAllDone, size: 38, lineWidth: 5) {
                    Text("\(day.completed)/\(day.total)")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Text(now, format: .dateTime.weekday(.abbreviated))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            Spacer(minLength: 0)
            if let focus = day.focus {
                FocusLabel(item: focus, now: now)
                Text(focus.title)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                DueText(item: focus, now: now)
            } else {
                AllDoneLabel(day: day)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct TodayMedium: View {
    let day: WidgetSnapshot.Day
    let now: Date

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(now, format: .dateTime.weekday(.wide))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                WidgetRing(progress: day.progress, isDone: day.isAllDone, size: 64, lineWidth: 7) {
                    Text(day.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                }
                Text("\(day.completed) of \(day.total) done")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 96, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                if let focus = day.focus {
                    FocusLabel(item: focus, now: now)
                    WidgetReminderRow(item: focus, now: now, emphasized: true)
                    ForEach(day.later.prefix(2)) { item in
                        WidgetReminderRow(item: item, now: now, emphasized: false)
                    }
                    Spacer(minLength: 0)
                } else {
                    Spacer(minLength: 0)
                    AllDoneLabel(day: day)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct TodayLarge: View {
    let day: WidgetSnapshot.Day
    let habits: [WidgetSnapshot.HabitItem]
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(now, format: .dateTime.weekday(.wide).month().day())
                        .font(.headline)
                    Text(day.overdue > 0 ? String(localized: "\(day.completed) of \(day.total) done · \(day.overdue) overdue")
                                         : String(localized: "\(day.completed) of \(day.total) done"))
                        .font(.caption)
                        .foregroundStyle(day.overdue > 0 ? Color.orange : Color.secondary)
                }
                Spacer(minLength: 0)
                WidgetRing(progress: day.progress, isDone: day.isAllDone, size: 40, lineWidth: 5) {
                    Text(day.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .minimumScaleFactor(0.7)
                }
            }

            if let focus = day.focus {
                VStack(alignment: .leading, spacing: 6) {
                    FocusLabel(item: focus, now: now)
                    WidgetReminderRow(item: focus, now: now, emphasized: true)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(focus.category.color.opacity(0.12)))

                if !day.later.isEmpty {
                    Text("LATER TODAY")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(day.later.prefix(habits.isEmpty ? 6 : 4)) { item in
                        WidgetReminderRow(item: item, now: now, emphasized: false)
                    }
                }
            } else {
                AllDoneLabel(day: day)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }

            Spacer(minLength: 0)

            if !habits.isEmpty {
                HStack(spacing: 8) {
                    ForEach(habits.prefix(4)) { habit in
                        HabitChip(habit: habit)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: Habits

struct HabitsWidgetContent: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    let family: WidgetFamily

    var body: some View {
        if let snapshot {
            let habits = snapshot.habits(at: date)
            if habits.isEmpty {
                WidgetMessage(symbol: "checkmark.seal", title: String(localized: "No habits today"),
                              detail: family == .systemSmall ? String(localized: "Add some in DailyOS") : String(localized: "Open DailyOS to add habits you want to build."))
            } else if family == .systemSmall {
                let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(habits.prefix(4)) { habit in
                        HabitButton(habit: habit, ringSize: 48, showsName: false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Habits")
                            .font(.headline)
                        Spacer()
                        Text("\(habits.filter(\.isComplete).count) of \(habits.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(habits.prefix(4)) { habit in
                            HabitButton(habit: habit, ringSize: 50, showsName: true)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        } else {
            WidgetMessage(symbol: "checkmark.seal", title: "DailyOS",
                          detail: WidgetStore.unavailableReason ?? String(localized: "Open DailyOS once to set up this widget."))
        }
    }
}

// MARK: Pieces

struct WidgetRing<Label: View>: View {
    let progress: Double
    var isDone = false
    var color: Color = .accentColor
    let size: CGFloat
    let lineWidth: CGFloat
    @ViewBuilder var label: Label

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(isDone ? Color.green : color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress > 0 ? 1 : 0)
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(.green)
            } else {
                label
            }
        }
        .frame(width: size, height: size)
        .widgetAccentable()
    }
}

private struct FocusLabel: View {
    let item: WidgetSnapshot.Item
    let now: Date

    var body: some View {
        let overdue = item.isOverdue(at: now)
        Text(overdue ? String(localized: "OVERDUE") : String(localized: "UP NEXT"))
            .font(.caption2.weight(.bold))
            .foregroundStyle(overdue ? Color.orange : Color.secondary)
    }
}

private struct DueText: View {
    let item: WidgetSnapshot.Item
    let now: Date

    var body: some View {
        Text(item.dueDate, style: .time)
            .font(.caption.monospacedDigit())
            .foregroundStyle(item.isOverdue(at: now) ? Color.orange : Color.secondary)
    }
}

private struct AllDoneLabel: View {
    let day: WidgetSnapshot.Day

    var body: some View {
        if day.isAllDone {
            Label("All done for today", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)
        } else {
            Label("Nothing scheduled", systemImage: "moon.stars")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

/// A reminder with a Done button (a circle that completes it) once its time has come.
struct WidgetReminderRow: View {
    let item: WidgetSnapshot.Item
    let now: Date
    let emphasized: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.category.symbolName)
                .font(.system(size: emphasized ? 12 : 10, weight: .semibold))
                .foregroundStyle(item.category.color)
                .frame(width: emphasized ? 26 : 22, height: emphasized ? 26 : 22)
                .background(Circle().fill(item.category.color.opacity(0.16)))
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(emphasized ? .subheadline.weight(.semibold) : .caption)
                    .lineLimit(1)
                if emphasized { DueText(item: item, now: now) }
            }
            Spacer(minLength: 4)
            if !emphasized { DueText(item: item, now: now) }
            if item.canAct(at: now) {
                Button(intent: CompleteReminderFromWidgetIntent(reminderID: item.reminderID, occurrence: item.occurrence)) {
                    if emphasized {
                        Label("Done", systemImage: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(item.category.color))
                            .contentShape(Capsule())
                    } else {
                        Image(systemName: "circle")
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                            .contentShape(Circle())
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark \(item.title) as done")
            }
        }
    }
}

private struct HabitChip: View {
    let habit: WidgetSnapshot.HabitItem

    var body: some View {
        Button(intent: LogHabitFromWidgetIntent(habitID: habit.id)) {
            VStack(spacing: 4) {
                WidgetRing(progress: habit.ratio, isDone: habit.isComplete, color: habit.color.color, size: 30, lineWidth: 3.5) {
                    Image(systemName: habit.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(habit.color.color)
                }
                Text(habit.name)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(habit.name), \(habit.count) of \(habit.goal)")
    }
}

/// A habit ring; tapping it adds one check-in for today.
private struct HabitButton: View {
    let habit: WidgetSnapshot.HabitItem
    let ringSize: CGFloat
    let showsName: Bool

    var body: some View {
        Button(intent: LogHabitFromWidgetIntent(habitID: habit.id)) {
            VStack(spacing: 4) {
                WidgetRing(progress: habit.ratio, isDone: habit.isComplete, color: habit.color.color,
                           size: ringSize, lineWidth: ringSize * 0.11) {
                    Image(systemName: habit.symbolName)
                        .font(.system(size: ringSize * 0.32, weight: .semibold))
                        .foregroundStyle(habit.color.color)
                }
                if showsName {
                    Text(habit.name)
                        .font(.caption2)
                        .lineLimit(1)
                    Text(habit.goal > 1 ? "\(habit.count.formatted())/\(habit.goal.formatted())" : (habit.isComplete ? String(localized: "Done") : String(localized: "To do")))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(habit.name), \(habit.count) of \(habit.goal)")
    }
}

private struct WidgetMessage: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
