import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var app = app

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 300)
        } detail: {
            detail(for: app.selection ?? .today)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.dsCanvas)
        }
        .sheet(item: $app.reminderEditor) { request in
            ReminderEditorView(request: request)
                .environment(app)
                .modelContainer(app.container)
        }
        .sheet(item: $app.habitEditor) { request in
            HabitEditorView(request: request)
                .environment(app)
                .modelContainer(app.container)
        }
        .sheet(item: $app.restoreRequest) { request in
            RestoreSheet(request: request)
                .environment(app)
        }
        .sheet(item: $app.welcome) { request in
            WelcomeView(request: request, notifications: app.notifications)
                .environment(app)
                .interactiveDismissDisabled()
        }
        .overlay(alignment: .top) {
            ZStack {
                if let alert = app.activeAlert {
                    ReminderAlertOverlay(alert: alert)
                        .id(alert.id)
                        .transition(alert.animation.transition(reduceMotion: reduceMotion))
                }
            }
            .animation(app.activeAlert?.animation.animation(reduceMotion: reduceMotion) ?? .default,
                       value: app.activeAlert?.id)
        }
        .overlay(alignment: .bottom) {
            if let toast = app.toast {
                Text(toast)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, DS.Spacing.l)
                    .padding(.vertical, DS.Spacing.s)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.dsCardBorder))
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    .padding(.bottom, DS.Spacing.xl)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .background(WindowAccessor { [openWindow] window in
            // Stored as soon as the window exists: a window hidden at launch never appears,
            // so `onAppear` would be too late.
            app.openMainWindowAction = { openWindow(id: "main") }
            app.registerMainWindow(window)
        })
        .task { app.start() }
    }

    @ViewBuilder
    private func detail(for item: SidebarItem) -> some View {
        switch item {
        case .today: TodayView()
        case .habits: HabitsView()
        case .schedule: ScheduleView()
        case .insights: InsightsView()
        case .settings: SettingsView()
        case .allReminders: ReminderListView(category: nil)
        case .category(let category): ReminderListView(category: category).id(category)
        }
    }
}

#Preview {
    RootView()
        .previewEnvironment()
        .frame(width: 1_240, height: 820)
}
