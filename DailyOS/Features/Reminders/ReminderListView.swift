import SwiftUI
import SwiftData

/// Where reminders are changed: all of them, or one friend's with their next visit and ideas.
struct ReminderListView: View {
    let friend: Friend?

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @AppStorage(Prefs.offToday) private var offNote = ""
    @State private var search = ""
    @State private var pendingDelete: Reminder?
    @State private var width: CGFloat = 1_000

    private var mine: [Reminder] { reminders.filter { friend == nil || $0.friend == friend } }

    private var filtered: [Reminder] {
        mine.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.notes.localizedCaseInsensitiveContains(search) }
            .sorted { ($0.friend.rawValue, $0.schedule.firstMinuteOfDay, $0.title) < ($1.friend.rawValue, $1.schedule.firstMinuteOfDay, $1.title) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                PageHeader(title: String(localized: "Reminders"), subtitle: subtitle) {
                    Button { app.newReminder(category: friend?.category) } label: { Label("Add Reminder", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .help("New Reminder (⌘N)")
                }
                FriendTabs(selected: friend)
                if let friend { FriendBanner(friend: friend, hasReminders: !mine.filter(\.isEnabled).isEmpty, isOff: DayNote.off(offNote, on: Date()).contains(friend)) }
                list(filtered)
                if let friend { IdeasGrid(friend: friend, reminders: reminders) }
            }
            .pageLayout()
        }
        .background(WidthReader(width: $width))
        .navigationTitle("Reminders")
        .searchable(text: $search, placement: .toolbar, prompt: "Search reminders")
        .confirmationDialog("Delete “\(pendingDelete?.title ?? "")”?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { reminder in
            Button("Delete Reminder", role: .destructive) { app.deleteReminder(reminder) }
        } message: { _ in
            Text("It won't remind you again.")
        }
    }

    private var subtitle: String {
        let count = String(localized: "\(mine.count) reminders")
        return friend == nil ? count + ", " + String(localized: "\(mine.filter(\.isEnabled).count) switched on") : count
    }

    @ViewBuilder
    private func list(_ items: [Reminder]) -> some View {
        VStack(spacing: 0) {
            if items.isEmpty {
                InlineEmptyState(symbol: search.isEmpty ? "bell.badge" : "magnifyingglass",
                                 title: search.isEmpty ? String(localized: "No reminders yet") : String(localized: "No matches"),
                                 message: search.isEmpty ? String(localized: "Add one, or start from an idea.") : String(localized: "Try a different search."))
            } else {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Text("When in the day").frame(width: timesWidth, alignment: .leading)
                    Color.clear.frame(width: ReminderRow.controlsWidth, height: 1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, DS.Spacing.l)
                .padding(.vertical, 7)
                ForEach(items) { reminder in
                    Divider()
                    ReminderRow(reminder: reminder, timesWidth: timesWidth) { pendingDelete = reminder }
                }
            }
        }
        .cardStyle(padding: 0)
    }

    private var timesWidth: CGFloat { width >= DS.wideLayoutWidth ? 210 : 130 }
}

/// All, and one tab for each friend.
private struct FriendTabs: View {
    let selected: Friend?
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                tab(nil, String(localized: "All"))
                ForEach(Friend.allCases) { tab($0, $0.title) }
            }
            .padding(1)
        }
    }

    private func tab(_ friend: Friend?, _ title: String) -> some View {
        let isOn = friend == selected
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { app.selection = friend.map(SidebarItem.friend) ?? .reminders } label: {
            HStack(spacing: 7) {
                if let friend { FriendTile(friend: friend, size: 28, radius: 7) }
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(isOn ? Color.dsOnInk : Color.primary)
            .padding(.leading, friend == nil ? 15 : 6)
            .padding(.trailing, friend == nil ? 15 : 11)
            .frame(height: 40)
            .background(shape.fill(isOn ? Color.dsInk : Color.dsCard))
            .overlay(shape.strokeBorder(Color.dsCardBorder))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The friend in their own landscape, with when they come next and a switch for today.
private struct FriendBanner: View {
    let friend: Friend
    let hasReminders: Bool
    let isOff: Bool
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack(alignment: .topLeading) {
            PixelPicture(image: FriendImages.banner(friend), alignment: .bottomLeading)
            VStack(alignment: .leading, spacing: 3) {
                Text(friend.title).font(.system(size: 21, weight: .bold))
                Text(next).font(.system(size: 13, weight: .medium)).monospacedDigit()
            }
            .foregroundStyle(FriendScene.isDark(friend) ? Color.white : Color(pixel: 0x10203A))
            .padding(.leading, 142)
            .padding(.top, 13)
            if hasReminders {
                Toggle("\(friend.title): \(String(localized: "Today"))", isOn: Binding(get: { !isOff }, set: { app.setOff(!$0, for: friend) }))
                    .toggleStyle(.switch)
                    .tint(Color.dsOn)
                    .labelsHidden()
                    .help("Give them the day off")
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(14)
            }
        }
        .frame(height: 132)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous))
    }

    private var next: String {
        guard hasReminders else { return String(localized: "No reminders yet") }
        if isOff { return String(localized: "Off for today") }
        guard let next = app.upcoming(500).first(where: { $0.reminder.friend == friend }) else { return String(localized: "Nothing coming up") }
        let time = Formatters.time(next.dueDate)
        return Calendar.current.isDateInToday(next.dueDate) ? String(localized: "Next at \(time)")
            : String(localized: "Next: \(Formatters.shortDate(next.dueDate) + ", " + time)")
    }
}

/// Ready-made reminders of theirs that aren't there yet.
private struct IdeasGrid: View {
    let friend: Friend
    let reminders: [Reminder]
    @Environment(AppModel.self) private var app

    var body: some View {
        let known = reminders.reduce(into: Set<String>()) { $0.formUnion(Translations.bundled.identities(of: $1.title)) }
        let ideas = friend.ideas.filter { known.isDisjoint(with: Translations.bundled.identities(of: $0.title)) }
        if !ideas.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ideas").font(.system(size: 15, weight: .semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 10)], spacing: 10) {
                    ForEach(ideas) { idea in
                        Button { app.newReminder(template: idea) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(idea.title).font(.dsHeadline)
                                    Text(idea.schedule.summary()).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: DS.Spacing.s)
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.dsBrand)
                                    .frame(width: 30, height: 30)
                                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.dsBrand.opacity(0.13)))
                            }
                            .cardStyle(padding: 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(idea.notes)
                    }
                }
                Text("Press an idea to change it before you add it.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ReminderRow: View {
    static let controlsWidth: CGFloat = 104

    let reminder: Reminder
    let timesWidth: CGFloat
    let onDelete: () -> Void

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: DS.Spacing.m) {
                FriendIcon(friend: reminder.friend).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.title).font(.dsHeadline).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(reminder.schedule.summary()).lineLimit(1)
                        if reminder.waitsForAnswer { Image(systemName: "pin.fill").help("Waits until you answer").accessibilityLabel("Waits until you answer") }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: DS.Spacing.m)
                DayLine(minutes: reminder.schedule.minutesOfDay, color: Color(pixel: Sprite.of(reminder.friend).body))
                    .frame(width: timesWidth - 26, height: 9)
                    .padding(.trailing, 26)
            }
            .opacity(reminder.isEnabled ? 1 : 0.45)
            HStack(spacing: DS.Spacing.l) {
                Toggle("Enabled", isOn: Binding(get: { reminder.isEnabled }, set: { app.setEnabled($0, for: reminder) }))
                    .toggleStyle(.switch)
                    .tint(Color.dsOn)
                    .controlSize(.small)
                    .labelsHidden()
                    .accessibilityLabel(reminder.title)
                Menu { menuItems } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("More actions")
                    .accessibilityLabel("More actions for \(reminder.title)")
            }
            .frame(width: Self.controlsWidth, alignment: .trailing)
        }
        .padding(.horizontal, DS.Spacing.l)
        .frame(height: 54)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { app.edit(reminder) }
        .contextMenu { menuItems }
        .accessibilityAction(named: "Edit Reminder") { app.edit(reminder) }
    }

    @ViewBuilder private var menuItems: some View {
        Button("Edit…", systemImage: "pencil") { app.edit(reminder) }
        Button("Duplicate", systemImage: "plus.square.on.square") { app.duplicate(reminder) }
        Button("Show the card now", systemImage: "play") { app.showNow(reminder) }
        Divider()
        Button("Delete…", systemImage: "trash", role: .destructive) { onDelete() }
    }
}

/// A day from 6 AM to midnight, with a square for each time.
private struct DayLine: View {
    let minutes: [Int]
    let color: Color

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(x: 0, y: size.height / 2 - 1, width: size.width, height: 2)), with: .color(.primary.opacity(0.1)))
            let step = minutes.count > 1 ? CGFloat(minutes[1] - minutes[0]) / 1_080 * (size.width - 8) : 100
            let side: CGFloat = step < 9 ? 4 : 7
            for minute in minutes {
                let share = min(max(CGFloat(minute - 360) / 1_080, 0), 1)
                let x = (share * (size.width - side)).rounded()
                context.fill(Path(CGRect(x: x, y: (size.height - side) / 2, width: side, height: side)), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Water") {
    ReminderListView(friend: .water)
        .previewEnvironment()
        .frame(width: 900, height: 700)
}
