import SwiftUI

/// The pause choices, for any menu. Shows Resume while paused.
struct PauseMenuItems: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let text = app.pauseText {
            Section("Paused \(text)") {
                Button("Resume Reminders") { app.resumeReminders() }
            }
        } else {
            Section("Pause All Reminders") {
                ForEach(PauseOption.allCases) { option in
                    Button(option.title) { app.pauseReminders(option) }
                }
            }
        }
    }
}

/// Says why nothing pops up right now, paused or in quiet hours, until when, and how to end
/// it. Hidden otherwise.
struct PausedCard: View {
    /// Quiet hours start and end with the clock, so this has to redraw each minute.
    let now: Date
    @Environment(AppModel.self) private var app
    private var quietHours = QuietHoursSetting()

    init(now: Date) { self.now = now }

    var body: some View {
        if let text = app.pauseText {
            banner(symbol: "pause.circle.fill", title: String(localized: "Paused \(text)")) {
                Button("Resume") { app.resumeReminders() }
            }
        } else if let end = quietHours.value.end(after: now) {
            banner(symbol: "moon.circle.fill", title: String(localized: "Quiet hours until \(Formatters.time(end))")) {
                Button("Turn Off") { app.turnOffQuietHours() }
            }
        }
    }

    private func banner<Action: View>(symbol: String, title: String, @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 22))
                .foregroundStyle(Color.dsBrand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text("No popups for now").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            action()
                .buttonStyle(.popup(.secondary, height: 28))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, DS.Spacing.m)
        .background(Color.dsCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.dsCardBorder))
        .accessibilityElement(children: .contain)
    }
}

/// The Quiet Hours setting, for views that redraw when it changes.
struct QuietHoursSetting: DynamicProperty {
    @AppStorage(Prefs.quietHoursEnabled) private var isEnabled = false
    @AppStorage(Prefs.quietStart) private var start = QuietHours.disabled.startMinutes
    @AppStorage(Prefs.quietEnd) private var end = QuietHours.disabled.endMinutes

    var value: QuietHours { QuietHours(isEnabled: isEnabled, startMinutes: start, endMinutes: end) }
}

/// A moon beside a reminder that's due in quiet hours: it's listed, but won't pop up.
struct QuietMark: View {
    let occurrence: ReminderOccurrence
    private var quietHours = QuietHoursSetting()

    init(occurrence: ReminderOccurrence) { self.occurrence = occurrence }

    var body: some View {
        if !occurrence.isResolved, occurrence.isSilenced(by: quietHours.value) {
            Image(systemName: "moon.fill")
                .imageScale(.small)
                .foregroundStyle(.secondary)
                .help("In quiet hours, so it won't pop up")
                .accessibilityLabel("In quiet hours, so it won't pop up")
        }
    }
}

/// Under a reminder's times in the editor, when quiet hours keep it from popping up.
struct QuietHoursNote: View {
    let schedule: ReminderSchedule
    private var quietHours = QuietHoursSetting()

    init(schedule: ReminderSchedule) { self.schedule = schedule }

    var body: some View {
        let hours = quietHours.value
        let range = "\(Formatters.time(minuteOfDay: hours.startMinutes)) – \(Formatters.time(minuteOfDay: hours.endMinutes))"
        switch hours.coverage(of: schedule) {
        case .none: EmptyView()
        case .some: note(String(localized: "Some of these times are in your quiet hours (\(range)), so they won't pop up."))
        case .all: note(String(localized: "This is in your quiet hours (\(range)), so it won't pop up."))
        }
    }

    private func note(_ text: String) -> some View {
        Label(text, systemImage: "moon.fill")
            .font(.caption)
            .foregroundStyle(.orange)
    }
}
