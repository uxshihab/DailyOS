import SwiftUI
import SwiftData

struct SidebarView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query(sort: [SortDescriptor(\Habit.sortOrder)]) private var habits: [Habit]
    @AppStorage(Prefs.showSidebarCounts) private var showCounts = true

    var body: some View {
        @Bindable var app = app
        let enabled = reminders.filter(\.isEnabled)

        List(selection: $app.selection) {
            Section {
                ForEach(SidebarItem.primary) { item in
                    SidebarLabel(item: item)
                        .badge(showCounts ? badge(for: item, enabled: enabled) : 0)
                        .tag(item)
                }
            }

            Section("Reminders") {
                SidebarLabel(item: .allReminders)
                    .badge(showCounts ? reminders.count : 0)
                    .tag(SidebarItem.allReminders)
                ForEach(ReminderCategory.allCases) { category in
                    SidebarLabel(item: .category(category))
                        .badge(showCounts ? enabled.filter { $0.category == category }.count : 0)
                        .tag(SidebarItem.category(category))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            Button { app.newReminder() } label: {
                Label("New Reminder", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, DS.Spacing.l)
            .padding(.vertical, DS.Spacing.m)
        }
    }

    private func badge(for item: SidebarItem, enabled: [Reminder]) -> Int {
        switch item {
        case .today:
            let engine = RecurrenceEngine()
            return enabled.reduce(0) { $0 + engine.occurrences(of: $1.schedule, on: Date()).count }
        case .habits:
            return habits.filter { !$0.isArchived }.count
        default:
            return 0
        }
    }
}

/// A title beside its icon tile, which follows the sidebar icon size chosen in System Settings.
private struct SidebarLabel: View {
    let item: SidebarItem
    @Environment(\.sidebarRowSize) private var rowSize

    var body: some View {
        Label {
            Text(item.title)
        } icon: {
            SymbolTile(symbol: item.symbolName, tint: item.tint, size: size)
        }
    }

    private var size: CGFloat {
        switch rowSize {
        case .small: 18
        case .large: 24
        default: 21
        }
    }
}

private extension SidebarItem {
    var tint: Color {
        switch self {
        case .today: .orange
        case .habits: .green
        case .schedule: .red
        case .insights: .blue
        case .settings: .gray
        case .allReminders: .dsBrand
        case .category(let category): category.color
        }
    }
}
