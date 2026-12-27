import SwiftUI

struct HabitCard: View {
    let habit: Habit
    let today: Date
    var onDelete: () -> Void

    @Environment(AppModel.self) private var app

    var body: some View {
        let calendar = Calendar.current
        let progress = habit.progress()
        let count = progress.count(on: today)
        let isComplete = progress.isComplete(on: today)
        let isScheduledToday = progress.isScheduled(on: today)
        let streak = progress.currentStreak(asOf: today)
        let best = progress.longestStreak(through: today)
        let week = calendar.days(startingAt: calendar.startOfWeek(for: today), count: 7)

        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(spacing: DS.Spacing.m) {
                SymbolTile(symbol: habit.symbolName, tint: habit.color.color, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(habit.name).font(.dsHeadline).lineLimit(1)
                    Text(scheduleText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Menu {
                    Button("Edit…", systemImage: "pencil") { app.edit(habit) }
                    Button("Archive", systemImage: "archivebox") { app.habitStore.setArchived(true, for: habit) }
                    Divider()
                    Button("Delete…", systemImage: "trash", role: .destructive) { onDelete() }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More actions")
                .accessibilityLabel("More actions for \(habit.name)")
            }

            HStack(spacing: DS.Spacing.l) {
                Label("\(streak)-day streak", systemImage: "flame.fill")
                    .foregroundStyle(streak > 0 ? Color.orange : Color.secondary)
                Label("Best \(best)", systemImage: "trophy")
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.medium))
            .contentTransition(.numericText())

            HStack(spacing: 0) {
                ForEach(week, id: \.self) { day in
                    DayDot(habit: habit, progress: progress, day: day, today: today)
                        .frame(maxWidth: .infinity)
                }
            }

            Divider()

            HStack(spacing: DS.Spacing.s) {
                if habit.targetCount > 1 {
                    Button { app.habitStore.decrement(habit, on: today) } label: { Image(systemName: "minus") }
                        .buttonStyle(.icon)
                        .disabled(count == 0)
                        .help("Remove one")
                        .accessibilityLabel("Remove one from \(habit.name)")
                    Text("\(count) / \(habit.targetCount) \(habit.unitLabel)")
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Button { app.habitStore.increment(habit, on: today) } label: { Image(systemName: "plus") }
                        .buttonStyle(.icon)
                        .help("Add one")
                        .accessibilityLabel("Add one to \(habit.name)")
                } else {
                    Text(isComplete ? String(localized: "Completed today") : (isScheduledToday ? String(localized: "Not done yet") : String(localized: "Rest day")))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    withAnimation(.snappy) { app.habitStore.toggle(habit, on: today) }
                } label: {
                    Label {
                        Text(isComplete ? String(localized: "Done") : String(localized: "Complete"))
                    } icon: {
                        Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isComplete ? Color.dsOn : Color.dsInk)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .buttonStyle(.app(height: 30))
            }
        }
        .cardStyle()
        .contextMenu {
            Button("Edit…") { app.edit(habit) }
            Button("Archive") { app.habitStore.setArchived(true, for: habit) }
        }
    }

    private var scheduleText: String {
        let days = Formatters.weekdayList(Set(habit.weekdays))
        return habit.targetCount > 1 ? "\(Formatters.number(habit.targetCount)) \(habit.unitLabel) · \(days)" : days
    }
}

/// One day in the habit's week: tap to toggle completion (past and today only).
private struct DayDot: View {
    let habit: Habit
    let progress: HabitProgress
    let day: Date
    let today: Date

    @Environment(AppModel.self) private var app

    var body: some View {
        let isFuture = day > Calendar.current.startOfDay(for: today) && !Calendar.current.isDate(day, inSameDayAs: today)
        let isScheduled = progress.isScheduled(on: day)
        let ratio = progress.ratio(on: day)
        let isToday = Calendar.current.isDate(day, inSameDayAs: today)
        let tint = habit.color.color

        Button {
            withAnimation(.snappy) { app.habitStore.toggle(habit, on: day) }
        } label: {
            VStack(spacing: 6) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isToday ? tint : Color.secondary)
                ZStack {
                    Circle().fill(isScheduled ? tint.opacity(0.12) : Color.dsSubtleFill)
                    Circle().trim(from: 0, to: ratio).stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .opacity(ratio > 0 && ratio < 1 ? 1 : 0)
                    if ratio >= 1 {
                        Circle().fill(tint)
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    }
                }
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(isToday ? tint : .clear, lineWidth: 1.5).padding(-3))
            }
            .opacity(isFuture ? 0.35 : (isScheduled ? 1 : 0.6))
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .help(day.formatted(.dateTime.weekday(.wide).month().day()))
        .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))), \(ratio >= 1 ? String(localized: "completed") : String(localized: "not completed"))")
    }
}
