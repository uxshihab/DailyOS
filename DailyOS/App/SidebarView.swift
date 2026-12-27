import SwiftUI
import SwiftData

struct SidebarView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query(sort: [SortDescriptor(\Habit.sortOrder)]) private var habits: [Habit]
    @AppStorage(Prefs.showSidebarCounts) private var showCounts = false
    @AppStorage(Prefs.keepReport) private var keepsReport = false

    var body: some View {
        List(selection: selection) {
            ForEach(SidebarItem.primary(withReport: keepsReport)) { item in
                SidebarLabel(item: item)
                    .badge(showCounts ? badge(for: item) : 0)
                    .tag(item)
            }
        }
        .listStyle(.sidebar)
    }

    /// One friend's reminders are still Reminders.
    private var selection: Binding<SidebarItem?> {
        Binding(get: { if case .friend = app.selection { return .reminders } else { return app.selection } },
                set: { app.selection = $0 })
    }

    private func badge(for item: SidebarItem) -> Int {
        switch item {
        case .reminders: reminders.filter(\.isEnabled).count
        case .habits: habits.filter { !$0.isArchived }.count
        default: 0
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
        case .reminders, .friend: .blue
        case .schedule: .red
        case .habits: .green
        case .insights: .purple
        case .settings: .gray
        }
    }
}
