import SwiftUI
import SwiftData

enum ScheduleMode: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: String(localized: "Day")
        case .week: String(localized: "Week")
        case .month: String(localized: "Month")
        }
    }
    var previous: String {
        switch self {
        case .day: String(localized: "Previous day")
        case .week: String(localized: "Previous week")
        case .month: String(localized: "Previous month")
        }
    }
    var next: String {
        switch self {
        case .day: String(localized: "Next day")
        case .week: String(localized: "Next week")
        case .month: String(localized: "Next month")
        }
    }
}

struct ScheduleView: View {
    @Environment(AppModel.self) private var app
    @State private var mode: ScheduleMode
    @State private var anchor = Date()

    init(mode: ScheduleMode = .week) { _mode = State(initialValue: mode) }

    private var calendar: Calendar { .current }

    private var range: DateInterval {
        switch mode {
        case .day:
            let start = calendar.startOfDay(for: anchor)
            return DateInterval(start: start, end: calendar.endOfDay(for: start))
        case .week:
            let start = calendar.startOfWeek(for: anchor)
            return DateInterval(start: start, end: calendar.date(byAdding: .day, value: 7, to: start) ?? start)
        case .month:
            let start = calendar.startOfWeek(for: calendar.startOfMonth(for: anchor))
            return DateInterval(start: start, end: calendar.date(byAdding: .day, value: 42, to: start) ?? start)
        }
    }

    private var title: String {
        switch mode {
        case .day:
            return anchor.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
        case .week:
            let end = calendar.date(byAdding: .day, value: 6, to: range.start) ?? range.start
            return String(localized: "\(range.start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day().year()))")
        case .month:
            return anchor.formatted(.dateTime.month(.wide).year())
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                header(isTight: false)
                header(isTight: true)
            }
            .padding(.horizontal, DS.contentPadding)
            .padding(.vertical, DS.Spacing.l)

            Divider()

            ScheduleContent(mode: $mode, anchor: $anchor, range: range)
        }
        .navigationTitle("Schedule")
    }

    /// In a small window the button is only a plus.
    private func header(isTight: Bool) -> some View {
        HStack(spacing: DS.Spacing.l) {
            Text(title)
                .font(.dsTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
            Picker("View", selection: $mode) {
                ForEach(ScheduleMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 210)
            HStack(spacing: 4) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.icon(size: AppButtonStyle.standardHeight, isSoft: true))
                    .help(mode.previous)
                    .accessibilityLabel(mode.previous)
                Button("Today") { withAnimation(.snappy) { anchor = Date() } }
                    .buttonStyle(.app())
                Button { step(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.icon(size: AppButtonStyle.standardHeight, isSoft: true))
                    .help(mode.next)
                    .accessibilityLabel(mode.next)
            }
            .fixedSize()
            Group {
                if isTight { addButton.labelStyle(.iconOnly) } else { addButton }
            }
            .buttonStyle(.app(.primary))
            .help("New Reminder (⌘N)")
            .fixedSize()
        }
    }

    private var addButton: some View {
        Button { app.newReminder(day: mode == .day ? anchor : Date()) } label: { Label("Add Reminder", systemImage: "plus") }
    }

    private func step(_ direction: Int) {
        let component: Calendar.Component = switch mode {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
        withAnimation(.snappy) {
            anchor = calendar.date(byAdding: component, value: direction, to: anchor) ?? anchor
        }
    }
}

/// Loads reminders and logs for the visible range and hands occurrences to the mode view.
private struct ScheduleContent: View {
    @Binding var mode: ScheduleMode
    @Binding var anchor: Date
    let range: DateInterval

    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]

    init(mode: Binding<ScheduleMode>, anchor: Binding<Date>, range: DateInterval) {
        _mode = mode
        _anchor = anchor
        self.range = range
        let start = range.start
        let end = range.end
        _logs = Query(filter: #Predicate<ReminderLog> { $0.occurrenceDate >= start && $0.occurrenceDate < end })
    }

    var body: some View {
        let occurrences = OccurrenceBuilder.occurrences(from: range.start, to: range.end, reminders: reminders, logs: logs)
        let openDay: (Date) -> Void = { day in
            withAnimation(.snappy) {
                anchor = day
                mode = .day
            }
        }
        switch mode {
        case .day:
            DayScheduleView(day: anchor, occurrences: occurrences)
        case .week:
            WeekScheduleView(start: range.start, occurrences: occurrences, onOpenDay: openDay)
        case .month:
            MonthScheduleView(month: anchor, gridStart: range.start, occurrences: occurrences, onOpenDay: openDay)
        }
    }
}

#Preview {
    ScheduleView()
        .previewEnvironment()
        .frame(width: 1_100, height: 760)
}
