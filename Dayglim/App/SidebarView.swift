import SwiftUI
import SwiftData

struct SidebarView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query(sort: [SortDescriptor(\Habit.sortOrder)]) private var habits: [Habit]
    @AppStorage(Prefs.showSidebarCounts) private var showCounts = false
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @FocusState private var isFocused: Bool

    private var items: [SidebarItem] { SidebarItem.primary(withReport: keepsReport) }

    /// One friend's reminders are still Reminders.
    private var selection: SidebarItem {
        if case .friend = app.selection { return .reminders }
        return app.selection ?? .today
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 3) {
                ForEach(items) { item in
                    SidebarRow(item: item, count: showCounts ? badge(for: item) : 0, isSelected: item == selection) {
                        app.selection = item
                        isFocused = true
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        // The arrow keys go up and down, as in any sidebar.
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            guard let index = items.firstIndex(of: selection) else { return }
            switch direction {
            case .up where index > 0: app.selection = items[index - 1]
            case .down where index < items.count - 1: app.selection = items[index + 1]
            default: break
            }
        }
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
/// macOS's own sidebar rows don't answer to the pointer, so these are drawn here, as in the Windows app.
struct SidebarRow: View {
    let item: SidebarItem
    let count: Int
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.sidebarRowSize) private var rowSize

    #if DEBUG
    /// Drawn as if it's pointed at, for the screenshots.
    static var pointedAt: SidebarItem?
    #endif

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                PixelTile(icon: item.icon, size: size)
                Text(item.title).font(.system(size: 13, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                Spacer(minLength: 0)
                if count > 0 { Text(Formatters.number(count)).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit() }
            }
            .padding(.horizontal, 8)
            .frame(height: size + 12)
        }
        .buttonStyle(RowStyle(isSelected: isSelected, isPointedAt: isPointedAt))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var isPointedAt: Bool {
        #if DEBUG
        return Self.pointedAt == item
        #else
        return false
        #endif
    }

    private var size: CGFloat {
        switch rowSize {
        case .small: 18
        case .large: 24
        // An even number leaves the same space on all sides of the icon.
        default: 22
        }
    }

    private struct RowStyle: ButtonStyle {
        let isSelected: Bool
        let isPointedAt: Bool

        func makeBody(configuration: Configuration) -> some View {
            RowBody(configuration: configuration, isSelected: isSelected, isPointedAt: isPointedAt)
        }
    }

    private struct RowBody: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        let isPointedAt: Bool
        @State private var isHovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            let step = configuration.isPressed ? 2 : (isHovering || isPointedAt ? 1 : 0)
            let levels: [Double] = isSelected ? [0.1, 0.13, 0.16] : [0, 0.055, 0.1]
            configuration.label
                .background(shape.fill(Color.dsInk.opacity(levels[step])))
                .contentShape(shape)
                .onHover { isHovering = $0 }
        }
    }
}

private extension SidebarItem {
    var icon: PixelIcon {
        switch self {
        case .today: .today
        case .reminders, .friend: .reminders
        case .schedule: .schedule
        case .habits: .habits
        case .insights: .report
        case .settings: .settings
        }
    }
}
