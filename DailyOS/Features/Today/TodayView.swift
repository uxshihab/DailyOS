import SwiftUI
import AppKit
import SwiftData

/// Who comes by today and when. Nothing on it has to be ticked.
struct TodayView: View {
    var body: some View {
        // Each minute, so what's next, the ribbon and the day itself stay current.
        TimelineView(.everyMinute) { context in
            TodayContent(now: context.date)
        }
    }
}

private struct TodayContent: View {
    let now: Date

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var logs: [ReminderLog]
    @AppStorage(Prefs.offToday) private var offNote = ""
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @AppStorage(Prefs.explainsLeaving) private var explainsLeaving = false
    @State private var width: CGFloat = 1_000
    private var quietHours = QuietHoursSetting()

    init(now: Date) {
        self.now = now
        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.endOfDay(for: start)
        _logs = Query(filter: #Predicate<ReminderLog> { $0.occurrenceDate >= start && $0.occurrenceDate < end })
    }

    var body: some View {
        let all = OccurrenceBuilder.occurrences(on: now, reminders: reminders, logs: logs)
        let days = FriendDay.all(reminders: reminders, today: all, off: DayNote.off(offNote, on: now))
        let status = FriendStatus(now: now, awake: app.awake(at: now), quietHours: quietHours.value, keepsReport: keepsReport)

        // In a small window the view is low, so it gets more sky, to keep the text off the trees.
        let height = min(max(width * 0.235, 236), 340)
        let rows = Int((height / max(width, 1) * CGFloat(DayView.width)).rounded(.up))

        ScrollView {
            VStack(spacing: 0) {
                TodayHeader(now: now, hasReminders: !reminders.isEmpty, sky: max(rows - DayView.height, 0))
                    .frame(height: height)
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    if let oldCopy = app.oldCopy { OldCopyNote(url: oldCopy) }
                    if explainsLeaving { LeavingNote { explainsLeaving = false } }
                    NotificationHealthCard(notifications: app.notifications)
                    if let error = app.storageError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .cardStyle()
                    }
                    if reminders.isEmpty {
                        TodayOnboardingCard()
                    } else {
                        cards(days, status)
                        DayRibbon(visits: days.filter { !$0.isOff }.flatMap(\.today), now: now, status: status)
                        TodayFacts(today: all, now: now, status: status)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, DS.Spacing.l)
                .frame(maxWidth: 1_280)
            }
        }
        .background(WidthReader(width: $width))
        .navigationTitle("Today")
    }

    private func cards(_ days: [FriendDay], _ status: FriendStatus) -> some View {
        VStack(spacing: DS.Spacing.m) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: DS.Spacing.m)], spacing: DS.Spacing.m) {
                ForEach(days.filter { $0.friend != .other }) { FriendCard(day: $0, status: status) }
            }
            if let other = days.first(where: { $0.friend == .other }) { FriendCard(day: other, status: status) }
        }
    }
}

/// How a friend's day reads: when they're next, or how many were done with a report.
struct FriendStatus {
    let now: Date
    /// Nothing pops up before this: now, or when a pause ends.
    let awake: Date
    let quietHours: QuietHours
    let keepsReport: Bool

    func text(for day: FriendDay) -> (text: String, isStrong: Bool) {
        if day.reminders.isEmpty { return (String(localized: "Add one"), false) }
        if day.active.isEmpty { return (String(localized: "Switched off"), false) }
        if day.isOff { return (String(localized: "Off for today"), false) }
        let came = day.came(by: now, quietHours: quietHours)
        if keepsReport, came > 0 {
            let done = day.done(by: now)
            return (String(localized: "\(done) of \(max(came, done)) so far"), true)
        }
        if let next = day.next(after: awake, quietHours: quietHours) {
            return (String(localized: "Next at \(Formatters.time(next.dueDate))"), true)
        }
        if day.today.isEmpty { return (String(localized: "Nothing today"), false) }
        return (came == 0 ? String(localized: "In quiet hours") : String(localized: "Done for today"), false)
    }
}

// MARK: The view, and what's next

private struct TodayHeader: View {
    let now: Date
    let hasReminders: Bool
    let sky: Int

    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(Prefs.userName) private var userName = ""
    @AppStorage(Prefs.notificationsEnabled) private var remindersOn = true

    var body: some View {
        // While it's quiet, it rains.
        let view = app.isPaused ? DayView.rain : DayView.at(now)
        ZStack(alignment: .topLeading) {
            DayViewPicture(view: view, sky: sky)
            VStack(alignment: .leading, spacing: 3) {
                Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 12, weight: .semibold))
                    .textCase(.uppercase)
                Text("\(greeting), \(displayName)").font(.system(size: 28, weight: .bold))
                Text(next).font(.system(size: 15))
            }
            .foregroundStyle(Color(pixel: view.ink))
            .padding(.leading, 28)
            .padding(.top, 24)
            .padding(.trailing, 190)
            .accessibilityElement(children: .combine)
            Button { app.newReminder() } label: {
                Label("Add Reminder", systemImage: "plus")
            }
            .buttonStyle(.app(.primary, height: 34))
            // Ink would be lost in a night sky.
            .environment(\.colorScheme, view == .night ? .dark : colorScheme)
            .help("New Reminder (⌘N)")
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 22)
            .padding(.trailing, 24)
        }
        .clipped()
    }

    private var next: String {
        guard hasReminders else { return String(localized: "Set up a few reminders to shape your day.") }
        guard remindersOn else { return String(localized: "Reminders are off") }
        if let quiet = app.quietUntilText ?? app.quietText { return String(localized: "\(quiet).") }
        guard let next = app.upcoming(1, now: now).first, Calendar.current.isDate(next.dueDate, inSameDayAs: now) else {
            return String(localized: "That's everyone for today.")
        }
        let who = next.reminder.friend.phrase(for: next.reminder.title)
        return String(localized: "Next up: \(who) in \(Formatters.until(next.dueDate, from: now)).")
    }

    private var displayName: String {
        let trimmed = userName.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return trimmed }
        return NSFullUserName().components(separatedBy: " ").first.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "there")
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: String(localized: "Good morning")
        case 12..<17: String(localized: "Good afternoon")
        case 17..<22: String(localized: "Good evening")
        default: String(localized: "Hello")
        }
    }
}

/// Told once to people who knew Dayglim before cards left by themselves.
private struct LeavingNote: View {
    let onClose: () -> Void
    @AppStorage(Prefs.cardSeconds) private var seconds = 5
    @AppStorage(Prefs.keepReport) private var keepsReport = false

    var body: some View {
        HStack(alignment: .center, spacing: DS.Spacing.l) {
            FriendIcon(friend: .other, cell: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text("Cards now leave by themselves").font(.dsHeadline)
                Text("One stays for \(seconds) seconds and goes, and you don't have to press anything. For medicine and the like, open the reminder and turn on “Wait until I answer”.")
                if keepsReport {
                    Text("Your ticks and streaks go on as before, because you've been keeping them. Settings can turn that off.")
                }
            }
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Got It", action: onClose).buttonStyle(.app())
        }
        .cardStyle()
    }
}

/// While the app is still here under its old name as well.
private struct OldCopyNote: View {
    let url: URL
    @State private var opensAtLogin = LaunchAtLoginService.isEnabled

    var body: some View {
        HStack(alignment: .center, spacing: DS.Spacing.l) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("DailyOS is now Dayglim").font(.dsHeadline)
                Text("Your reminders, habits and settings came along. The old DailyOS is still on this Mac: quit it if it's open and move it to the Trash, so nothing reminds you twice.")
                    .foregroundStyle(.secondary)
                Toggle("Open Dayglim when you log in", isOn: $opensAtLogin)
                    .toggleStyle(.checkbox)
                    .padding(.top, 4)
                    .onChange(of: opensAtLogin) { _, isOn in try? LaunchAtLoginService.setEnabled(isOn) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }.buttonStyle(.app(.primary))
        }
        .cardStyle()
    }
}

// MARK: The friends

/// One friend: what they bring, when they're next, and a switch that gives them the day off.
/// Clicking the card opens their reminders.
private struct FriendCard: View {
    let day: FriendDay
    let status: FriendStatus

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Prefs.animationsEnabled) private var animates = true
    @State private var pointedSince: Date?
    @State private var showsMenu = false

    private var isOn: Bool { !day.active.isEmpty && !day.isOff }

    private var detail: String {
        guard day.friend == .other, !day.active.isEmpty else { return day.summary }
        return day.active.map(\.title).joined(separator: ", ")
    }

    var body: some View {
        let (text, isStrong) = status.text(for: day)
        HStack(spacing: 0) {
            Button {
                if day.reminders.isEmpty { app.newReminder(category: day.friend.category) } else { showsMenu = true }
            } label: {
                HStack(spacing: 13) {
                    FriendPicture(friend: day.friend, start: isOn ? pointedSince : nil)
                        .frame(width: 80)
                        .opacity(isOn ? 1 : 0.42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(day.friend.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(isOn ? .primary : .secondary)
                        Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                        Text(text)
                            .font(.system(size: 12, weight: isStrong ? .semibold : .regular))
                            .foregroundStyle(isStrong ? .primary : .secondary)
                            .monospacedDigit()
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showsMenu, arrowEdge: .bottom) { FriendMenu(day: day, status: status) { showsMenu = false } }
            if day.reminders.isEmpty {
                Button { app.newReminder(category: day.friend.category) } label: { Image(systemName: "plus") }
                    .buttonStyle(.icon)
                    .help("Add Reminder")
                    .accessibilityLabel("Add Reminder")
                    .padding(.trailing, DS.Spacing.m)
            } else {
                Toggle(day.friend.title, isOn: Binding(get: { isOn }, set: { app.turn(day, on: $0) }))
                    .toggleStyle(.switch)
                    .tint(Color.dsOn)
                    .labelsHidden()
                    .help(isOn ? String(localized: "Give them the day off") : "")
                    .padding(.trailing, 14)
            }
        }
        .frame(height: day.friend == .other ? 70 : 90)
        .background(isOn ? Color.dsCard : Color.dsSubtleFill)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous).strokeBorder(Color.dsCardBorder))
        .onHover { inside in
            guard animates, !reduceMotion else { return }
            pointedSince = inside ? Date().addingTimeInterval(-0.6) : nil
        }
        .accessibilityElement(children: .contain)
    }
}

/// What a friend's card opens: their reminders, and what can be done with the next one.
struct FriendMenu: View {
    let day: FriendDay
    let status: FriendStatus
    let close: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let next = day.next(after: status.awake, quietHours: status.quietHours)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: DS.Spacing.m) {
                FriendTile(friend: day.friend, size: 44, radius: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(day.friend.title).font(.system(size: 15, weight: .semibold))
                    Text(day.isOff ? String(localized: "Off for today") : String(localized: "\(day.today.count) today"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
            ViewThatFits(in: .vertical) {
                list
                ScrollView { list }
            }
            .frame(maxHeight: 230)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                if let example = next?.reminder ?? day.active.first ?? day.reminders.first {
                    entry("play.fill", String(localized: "Show the card now")) { app.showNow(example) }
                }
                if let next {
                    HStack(spacing: 5) {
                        Image(systemName: "clock").frame(width: 22)
                        Text("Later")
                        Spacer(minLength: DS.Spacing.s)
                        ForEach([10, 30, 60], id: \.self) { minutes in
                            Button(Formatters.duration(minutes: minutes)) {
                                close()
                                app.postpone(next, minutes: minutes)
                            }
                            .buttonStyle(.app(height: 24))
                            .accessibilityLabel("\(Formatters.duration(minutes: minutes)) later")
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 5)
                    entry("arrow.right", String(localized: "Skip the next one"), detail: Formatters.time(next.dueDate)) { app.skipAhead(next) }
                }
                if let skipped = day.skippedAhead(of: status.now) {
                    entry("arrow.uturn.backward", String(localized: "Bring back the skipped one"), detail: Formatters.time(skipped.date)) {
                        app.undo(skipped.reminder, occurrence: skipped.date)
                    }
                }
                entry("plus", String(localized: "Add another")) { app.newReminder(category: day.friend.category) }
            }
            .font(.system(size: 13))
        }
        .padding(14)
        .frame(width: 320)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(day.reminders.sorted { $0.schedule.firstMinuteOfDay < $1.schedule.firstMinuteOfDay }) { reminder in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(reminder.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text(reminder.isEnabled ? reminder.schedule.summary() : String(localized: "Switched off"))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .opacity(reminder.isEnabled ? 1 : 0.6)
                    Spacer(minLength: DS.Spacing.s)
                    Button("Edit") {
                        close()
                        app.edit(reminder)
                    }
                    .buttonStyle(.app(.quiet, height: 26))
                    .accessibilityLabel("Edit \(reminder.title)")
                }
            }
        }
    }

    private func entry(_ symbol: String, _ title: String, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            close()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).frame(width: 22)
                Text(title)
                Spacer(minLength: DS.Spacing.s)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHighlight(cornerRadius: DS.Radius.s)
    }
}

// MARK: The day from morning to night

private struct DayRibbon: View {
    let visits: [ReminderOccurrence]
    let now: Date
    let status: FriendStatus
    @Environment(AppModel.self) private var app

    private static let height: CGFloat = 122
    private static let floor: CGFloat = height - 23

    private func hour(_ date: Date) -> Double { date.timeIntervalSince(Calendar.current.startOfDay(for: now)) / 3_600 }

    var body: some View {
        let shown = visits.filter { !($0.isSkipped && $0.date > now) }.sorted { $0.dueDate < $1.dueDate }
        let heard = shown.filter { !$0.isSilenced(by: status.quietHours) }
        let earlier = heard.filter { $0.dueDate <= now }.count
        let ahead = heard.filter { $0.dueDate > status.awake }.count

        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("The day").font(.system(size: 15, weight: .semibold))
                Text("\(earlier) earlier, \(ahead) to come").font(.system(size: 13)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if app.isPaused {
                    Button("Resume") { app.resumeReminders() }
                } else {
                    Button("Quiet for an hour") { app.pauseReminders(.hour) }
                }
            }
            .buttonStyle(.app(height: 28))
            GeometryReader { space in
                ribbon(shown, scale: DayScale(first: shown.first.map { hour($0.dueDate) }, last: shown.last.map { hour($0.dueDate) }, width: space.size.width))
            }
            .frame(height: Self.height)
        }
        .cardStyle()
    }

    private func ribbon(_ shown: [ReminderOccurrence], scale: DayScale) -> some View {
        let levels = Self.levels(shown.map { scale.x(hour($0.dueDate)) })
        let current = hour(now)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(bands(scale).enumerated()), id: \.offset) { _, band in
                RoundedRectangle(cornerRadius: 6).fill(Color.dsSubtleFill)
                    .frame(width: band.upperBound - band.lowerBound, height: Self.floor - 2)
                    .offset(x: band.lowerBound, y: 2)
            }
            Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 2).offset(y: Self.floor)
            ForEach(scale.labels, id: \.self) { label in
                Text(Formatters.hourLabel(label % 24))
                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize()
                    .frame(width: 60)
                    .offset(x: scale.x(Double(label)) - 30, y: Self.floor + 6)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, occurrence in
                VisitMark(occurrence: occurrence, status: status)
                    .offset(x: scale.x(hour(occurrence.dueDate)) - 13, y: Self.floor - 30 * CGFloat(levels[index] + 1))
            }
            if current >= scale.first, current <= scale.last {
                Rectangle().fill(Color.dsNow).frame(width: 2, height: Self.floor).offset(x: scale.x(current) - 1)
                Rectangle().fill(Color.dsNow).frame(width: 10, height: 10).offset(x: scale.x(current) - 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Grey while it's quiet: during a pause, and in quiet hours.
    private func bands(_ scale: DayScale) -> [ClosedRange<CGFloat>] {
        var hours: [(Double, Double)] = []
        if status.awake > now { hours.append((hour(now), hour(status.awake))) }
        hours += status.quietHours.bands.map { (Double($0.lowerBound) / 60, Double($0.upperBound) / 60) }
        return hours.compactMap { from, to in
            let start = max(from, scale.first), end = min(to, scale.last)
            return end > start ? scale.x(start)...scale.x(end) : nil
        }
    }

    /// Friends who come at about the same time stand on each other's shoulders.
    private static func levels(_ places: [CGFloat]) -> [Int] {
        var ends = [CGFloat](repeating: -.greatestFiniteMagnitude, count: 3)
        return places.map { x in
            let level = ends.firstIndex { x - $0 >= 25 } ?? ends.indices.min { ends[$0] < ends[$1] } ?? 0
            ends[level] = x
            return level
        }
    }
}

/// Places the hours of a day along a width: from 7 AM to 11 PM, or wider when something is due outside that.
private struct DayScale {
    let first, last: Double
    let width: CGFloat

    init(first: Double?, last: Double?, width: CGFloat) {
        self.first = min(7, (first ?? 7).rounded(.down))
        self.last = min(max(23, ((last ?? 23) + 0.5).rounded(.up)), 24.5)
        self.width = width
    }

    func x(_ hour: Double) -> CGFloat { 14 + CGFloat((hour - first) / (last - first)) * (width - 28) }
    var labels: [Int] { (0...24).filter { $0 % 2 == 0 && Double($0) >= first && Double($0) < last } }
}

/// One visit: faded once it has been, with a green dot when it was answered. Clicking it offers what can be done.
private struct VisitMark: View {
    let occurrence: ReminderOccurrence
    let status: FriendStatus
    @Environment(AppModel.self) private var app

    var body: some View {
        let isAnswered = status.keepsReport && occurrence.isDone
        let isFaint = occurrence.dueDate <= status.awake || occurrence.isSilenced(by: status.quietHours)
        Menu {
            Section("\(occurrence.reminder.title), \(Formatters.time(occurrence.dueDate))") {
                OccurrenceMenuItems(occurrence: occurrence, now: status.now)
            }
        } label: {
            FriendIcon(friend: occurrence.reminder.friend)
                .opacity(isAnswered || !isFaint ? 1 : 0.3)
                .frame(width: 26, height: 30, alignment: .bottom)
                .overlay(alignment: .bottomTrailing) {
                    if isAnswered { Circle().fill(Color.dsOn).frame(width: 8, height: 8) }
                }
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(occurrence.reminder.title), \(Formatters.time(occurrence.dueDate))")
        .accessibilityLabel("\(occurrence.reminder.title), \(Formatters.time(occurrence.dueDate))")
    }
}

// MARK: What Dayglim knows by itself

private struct TodayFacts: View {
    let today: [ReminderOccurrence]
    let now: Date
    let status: FriendStatus
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.breaksToday) private var breaksNote = ""

    var body: some View {
        let came = today.filter { $0.date <= now && !$0.isSilenced(by: status.quietHours) }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.m), count: status.keepsReport ? 4 : 3), spacing: DS.Spacing.m) {
            fact(sinceBreak, String(localized: "at your Mac without a break"))
            fact(Formatters.number(DayNote.breaks(breaksNote, on: now)), String(localized: "breaks today, noticed on their own"))
            quiet
            if status.keepsReport {
                fact(String(localized: "\(came.filter(\.isResolved).count) of \(came.count)"), String(localized: "answered, the rest left blank"))
            }
        }
    }

    private var sinceBreak: String {
        let minutes = Int(now.timeIntervalSince(app.activeSince ?? now) / 60)
        return minutes < 1 ? String(localized: "Just started") : Formatters.duration(minutes: minutes)
    }

    private var quiet: some View {
        if status.awake > now {
            let isTomorrow = status.awake == Calendar.current.endOfDay(for: now)
            return fact(isTomorrow ? String(localized: "Tomorrow") : Formatters.time(status.awake), String(localized: "quiet until then"))
        }
        guard status.quietHours.isEnabled else { return fact(String(localized: "Off"), String(localized: "Quiet hours")) }
        if let end = status.quietHours.end(after: now) { return fact(Formatters.time(end), String(localized: "quiet hours end")) }
        return fact(Formatters.time(minuteOfDay: status.quietHours.startMinutes), String(localized: "quiet hours begin"))
    }

    private func fact(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 21, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .cardStyle(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    TodayView()
        .previewEnvironment()
        .frame(width: 1_000, height: 760)
}
