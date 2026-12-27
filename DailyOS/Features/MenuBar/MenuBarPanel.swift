import SwiftUI
import SwiftData

/// The panel that opens from the menu bar: who comes next and when, who has the day off,
/// what's coming up, and quiet for a while.
struct MenuBarPanel: View {
    static let width: CGFloat = 340

    var body: some View {
        TimelineView(.everyMinute) { context in
            MenuBarPanelContent(now: context.date)
        }
        .frame(width: Self.width)
        // On a short screen the middle scrolls, so the view and the footer always show.
        .frame(maxHeight: (NSScreen.main?.visibleFrame.height ?? 800) - 30)
    }
}

private struct MenuBarPanelContent: View {
    let now: Date

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]
    @AppStorage(Prefs.offToday) private var offNote = ""
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @AppStorage(Prefs.notificationsEnabled) private var remindersOn = true
    private var quietHours = QuietHoursSetting()

    init(now: Date) {
        self.now = now
        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.endOfDay(for: start)
        _logs = Query(filter: #Predicate<ReminderLog> { $0.occurrenceDate >= start && $0.occurrenceDate < end })
    }

    private var isQuiet: Bool { app.isPaused || quietHours.value.end(after: now) != nil }

    var body: some View {
        let all = OccurrenceBuilder.occurrences(on: now, reminders: reminders, logs: logs)
        let coming = app.upcoming(150, now: now)
        let middle = sections(all: all, coming: coming)
        VStack(spacing: 0) {
            DayViewPicture(view: app.isPaused ? .rain : DayView.at(now)).frame(height: 104).clipped()
            ViewThatFits(in: .vertical) {
                middle
                ScrollView { middle }
            }
            footer
        }
    }

    private func sections(all: [ReminderOccurrence], coming: [ReminderOccurrence]) -> some View {
        let next = nextText(coming.first)
        // For those who keep a report: the last few, to answer after they've left.
        let asked = keepsReport ? Array(all.filter { $0.date <= now && !$0.isSilenced(by: quietHours.value) && !$0.isSkipped }.reversed().prefix(3)) : []
        let later = others(coming)
        return VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 2) {
                Text(next.title).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                Text(next.detail).font(.system(size: 12.5)).foregroundStyle(.secondary).monospacedDigit()
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)

            NotificationHealthCard(notifications: app.notifications, style: .compact, blockingOnly: true)
            if reminders.isEmpty {
                welcome
            } else {
                mainButton
                friends(FriendDay.all(reminders: reminders, today: all, off: DayNote.off(offNote, on: now)))
                if !asked.isEmpty {
                    box(String(localized: "Did you do these?")) {
                        ForEach(asked) { occurrence in
                            PanelRow(occurrence: occurrence, time: Formatters.time(occurrence.date)) {
                                CompletionButton(isDone: occurrence.isDone, tint: .dsOn) { withAnimation(.snappy) { app.toggleCompletion(occurrence) } }
                            }
                        }
                    }
                }
                if !later.isEmpty {
                    box(isQuiet ? String(localized: "After that") : String(localized: "Coming up")) {
                        ForEach(later.prefix(asked.isEmpty ? 3 : 2)) { occurrence in
                            PanelRow(occurrence: occurrence, time: day(of: occurrence.dueDate)) { EmptyView() }
                        }
                    }
                }
                if !app.isPaused, remindersOn { quietChoices }
            }
        }
        .padding(14)
    }

    /// After the next one, whoever else is coming. With only one reminder, its next times.
    private func others(_ coming: [ReminderOccurrence]) -> [ReminderOccurrence] {
        let rest = isQuiet ? coming[...] : coming.dropFirst()
        var seen: Set<UUID> = isQuiet ? [] : Set(coming.first.map { [$0.reminder.uuid] } ?? [])
        let distinct = rest.filter { seen.insert($0.reminder.uuid).inserted }
        return distinct.count < 2 ? Array(rest) : distinct
    }

    private func nextText(_ next: ReminderOccurrence?) -> (title: String, detail: String) {
        if reminders.isEmpty {
            return (String(localized: "Welcome to DailyOS"), String(localized: "Add a starter set of reminders for water, breaks, posture and rest, or create your own."))
        }
        if !remindersOn { return (String(localized: "Reminders are off"), String(localized: "No popups for now")) }
        if let text = app.quietUntilText { return (text, String(localized: "Nothing pops up before then.")) }
        if let hold = app.holdReason { return (String(localized: "Reminders on hold \(hold.phrase)"), String(localized: "They come when you're free.")) }
        if let text = app.quietText { return (text, String(localized: "Nothing pops up before then.")) }
        guard let next else { return (String(localized: "That's everyone for today"), String(localized: "Nothing coming up")) }
        guard Calendar.current.isDate(next.dueDate, inSameDayAs: now) else {
            return (String(localized: "That's everyone for today"), String(localized: "Next: \(day(of: next.dueDate))"))
        }
        return (next.reminder.title, String(localized: "in \(Formatters.until(next.dueDate, from: now)), at \(Formatters.time(next.dueDate))"))
    }

    private func day(of date: Date) -> String {
        let time = Formatters.time(date), calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return time }
        return calendar.isDate(date, inSameDayAs: calendar.endOfDay(for: now)) ? String(localized: "Tomorrow, \(time)") : "\(Formatters.shortDate(date)), \(time)"
    }

    // MARK: Pieces

    private var welcome: some View {
        HStack {
            Button { app.addRecommendedReminders() } label: { Label("Add Recommended", systemImage: "sparkles") }
                .buttonStyle(.popup(.primary))
            Button("Create Your Own") {
                app.showMainWindow()
                app.newReminder()
            }
            .buttonStyle(.popup(.quiet))
        }
    }

    /// Ends whatever keeps it quiet.
    @ViewBuilder private var mainButton: some View {
        if !remindersOn {
            Button("Turn On") {
                remindersOn = true
                app.scheduleNotificationRefresh()
            }
            .buttonStyle(.popup(.primary, fillsWidth: true, height: 38))
        } else if app.isPaused {
            Button("Resume now") { app.resumeReminders() }.buttonStyle(.popup(.primary, fillsWidth: true, height: 38))
        } else if isQuiet {
            Button("Turn off quiet hours") { app.turnOffQuietHours() }.buttonStyle(.popup(.primary, fillsWidth: true, height: 38))
        }
    }

    /// A friend's picture gives them the day off, or calls them back.
    private func friends(_ days: [FriendDay]) -> some View {
        HStack(spacing: 4) {
            ForEach(days) { day in
                Button {
                    if day.active.isEmpty { app.showMainWindow(selecting: .friend(day.friend)) } else { app.setOff(!day.isOff, for: day.friend) }
                } label: {
                    VStack(spacing: 5) {
                        FriendTile(friend: day.friend, size: 40, radius: 11)
                            .opacity(day.active.isEmpty || day.isOff || app.isPaused ? 0.42 : 1)
                        Text(day.friend.title)
                            .font(.system(size: 10.5, weight: .medium))
                            .strikethrough(day.isOff)
                            .foregroundStyle(day.isOff ? .secondary : .primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(day.active.isEmpty ? String(localized: "No reminders") : (day.isOff ? String(localized: "Off for today. Click to bring them back.") : String(localized: "Click to give them the day off.")))
                .accessibilityLabel(day.friend.title)
                .accessibilityValue(day.isOff ? String(localized: "Off for today") : "")
            }
        }
    }

    private func box<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            rows()
        }
        .padding(.horizontal, 13)
        .padding(.top, 10)
        .padding(.bottom, 7)
        .background(Color.dsCard, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.dsCardBorder))
    }

    private var quietChoices: some View {
        // In a longer language the words go above the buttons.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                Text("Quiet for").font(.system(size: 13)).fixedSize()
                quietButtons
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Quiet for").font(.system(size: 13))
                HStack(spacing: 7) { quietButtons }
            }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var quietButtons: some View {
        Button("30 min") { app.pauseReminders(.halfHour) }
        Button("1 hour") { app.pauseReminders(.hour) }
        Button("Rest of today") { app.pauseReminders(.untilTomorrow) }
    }

    private var footer: some View {
        HStack(spacing: DS.Spacing.xs) {
            Button("Open DailyOS") { app.showMainWindow() }
                .buttonStyle(.popup(.quiet, height: 28))
            Spacer()
            Button {
                app.showMainWindow()
                app.newReminder()
            } label: { Image(systemName: "plus") }
                .buttonStyle(.glassIcon)
                .help("New Reminder")
                .accessibilityLabel("New Reminder")
            Menu {
                Button("Settings…") { app.showMainWindow(selecting: .settings) }
                Divider()
                Button("Quit DailyOS") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.button)
            .buttonStyle(.glassIcon)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Settings and Quit")
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, DS.Spacing.s)
        .background(Color.primary.opacity(0.04))
    }
}

/// A small rounded button, three of which fit beside "Quiet for".
private struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.075)))
            .contentShape(Rectangle())
    }
}

private struct PanelRow<Trailing: View>: View {
    let occurrence: ReminderOccurrence
    let time: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 9) {
            FriendIcon(friend: occurrence.reminder.friend, cell: 1.75).frame(width: 26)
            Text(occurrence.reminder.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Spacer(minLength: DS.Spacing.s)
            Text(time).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit().fixedSize()
            trailing()
        }
        .frame(height: 34)
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    MenuBarPanel()
        .previewEnvironment()
}
