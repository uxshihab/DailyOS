import SwiftUI

/// The first-launch welcome: what DailyOS does, notifications (asked for before anything
/// else, since reminders are the whole point), and a starter set of reminders.
struct WelcomeView: View {
    @Environment(AppModel.self) private var app
    @ObservedObject var notifications: NotificationService
    @State private var step: WelcomeStep
    @State private var name = UserDefaults.standard.string(forKey: Prefs.userName) ?? ""
    @State private var chosen: Set<ReminderTemplate.ID>

    private let templates = ReminderCategory.recommendedTemplates

    init(request: WelcomeRequest, notifications: NotificationService) {
        self.notifications = notifications
        _step = State(initialValue: request.step)
        _chosen = State(initialValue: Set(ReminderCategory.recommendedTemplates.map(\.id)))
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .hello: HelloStep(name: $name)
                case .reminders: StarterRemindersStep(templates: templates, chosen: $chosen)
                case .notifications: NotificationsStep(notifications: notifications)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(DS.Spacing.xxl)

            Divider()
            HStack {
                StepDots(current: step)
                Spacer()
                if step == .hello {
                    Button("Skip") { app.skipWelcome() }
                        .keyboardShortcut(.cancelAction)
                } else if step == .notifications && needsPermission {
                    // Possible, but a second, quieter choice: without notifications DailyOS
                    // can only remind you while its window is open.
                    Button("Not Now") { move(1) }
                } else {
                    Button("Back") { move(-1) }
                }
                Button(primaryTitle) {
                    switch step {
                    case .notifications where needsPermission:
                        Task { await app.allowNotifications() }
                    case .reminders:
                        app.finishWelcome(name: name, templates: templates.filter { chosen.contains($0.id) })
                    default:
                        move(1)
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, DS.Spacing.xl)
            .padding(.vertical, DS.Spacing.m)
        }
        .frame(width: 560, height: 520)
    }

    private var primaryTitle: String {
        switch step {
        case .hello: "Continue"
        case .notifications: needsPermission ? "Allow Notifications" : "Continue"
        case .reminders: chosen.isEmpty ? "Start Without Reminders" : "Start Using DailyOS"
        }
    }

    private var needsPermission: Bool { notifications.authorizationStatus == .notDetermined }

    private func move(_ offset: Int) {
        guard let next = WelcomeStep(rawValue: step.rawValue + offset) else { return }
        withAnimation(.snappy) { step = next }
    }
}

private struct StepDots: View {
    let current: WelcomeStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(WelcomeStep.allCases, id: \.self) { step in
                Circle()
                    .fill(step == current ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(current.rawValue + 1) of \(WelcomeStep.allCases.count)")
    }
}

private struct HelloStep: View {
    @Binding var name: String

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            HStack(spacing: DS.Spacing.l) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to DailyOS")
                        .font(.largeTitle.weight(.semibold))
                    Text("Small, regular breaks for a healthier day at your Mac.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                Feature(symbol: "bell.badge", tint: .blue, title: "Reminders that fit your day",
                        detail: "Water, movement, eye breaks, meals and rest. They hold while you're away or presenting, then catch up gently.")
                Feature(symbol: "checkmark.circle", tint: .green, title: "Habits and history",
                        detail: "Check in from the window, the menu bar, widgets or Siri, and see how your week went.")
                Feature(symbol: "lock.shield", tint: .orange, title: "Private by design",
                        detail: "No account and no tracking. Everything stays on this Mac, with daily backups.")
            }

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("What should DailyOS call you?")
                    .font(.dsHeadline)
                TextField("First name (optional)", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
            }
        }
    }
}

private struct Feature: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dsHeadline)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StarterRemindersStep: View {
    let templates: [ReminderTemplate]
    @Binding var chosen: Set<ReminderTemplate.ID>

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pick your starting reminders")
                    .font(.title.weight(.semibold))
                Text("A gentle set to begin with. You can change the times, or add more from each category, at any time.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                ForEach(templates) { template in
                    Toggle(isOn: binding(for: template)) {
                        HStack(spacing: DS.Spacing.m) {
                            CategoryIcon(category: template.category, size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(template.title).font(.dsHeadline)
                                Text("\(template.category.title) · \(template.schedule.summary())")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .padding(.vertical, 7)
                    .padding(.horizontal, DS.Spacing.s)
                    if template.id != templates.last?.id { Divider().padding(.leading, 64) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))

            HStack {
                Button("Select All") { chosen = Set(templates.map(\.id)) }
                Button("Select None") { chosen = [] }
            }
            .buttonStyle(.link)
            .font(.callout)
        }
    }

    private func binding(for template: ReminderTemplate) -> Binding<Bool> {
        Binding(get: { chosen.contains(template.id) },
                set: { isOn in if isOn { chosen.insert(template.id) } else { chosen.remove(template.id) } })
    }
}

private struct NotificationsStep: View {
    @Environment(AppModel.self) private var app
    @ObservedObject var notifications: NotificationService
    @AppStorage(Prefs.showMenuBarItem) private var showMenuBarItem = true
    @State private var opensAtLogin = LaunchAtLoginService.isEnabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up notifications")
                    .font(.title.weight(.semibold))
                Text("Reminders arrive as notifications, even when DailyOS is closed. Two quick steps make sure you never miss one.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                SetupRow(number: 1, state: permissionState, title: permissionTitle, detail: permissionDetail) {
                    switch notifications.authorizationStatus {
                    case .notDetermined:
                        Button("Allow Notifications") { Task { await app.allowNotifications() } }
                    case .denied:
                        Button("Open Notification Settings") { NotificationService.openSystemSettings() }
                    default:
                        EmptyView()
                    }
                }
                Divider().padding(.leading, 52)
                SetupRow(number: 2, state: styleState, title: styleTitle, detail: styleDetail) {
                    if notifications.isAuthorized && notifications.alertStyle != .alert {
                        Button("Open Notification Settings") { NotificationService.openSystemSettings() }
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Toggle("Show DailyOS in the menu bar", isOn: $showMenuBarItem)
                    .onChange(of: showMenuBarItem) { _, _ in app.applyMenuBarSettings() }
                Toggle("Open DailyOS when you log in, so reminders keep coming after a restart", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, enabled in
                        do {
                            try LaunchAtLoginService.setEnabled(enabled)
                            loginError = nil
                        } catch {
                            loginError = "macOS didn't allow this. You can turn it on later in Settings → General."
                            opensAtLogin = LaunchAtLoginService.isEnabled
                        }
                    }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.orange)
                }
            }
            .toggleStyle(.checkbox)
        }
        .task { await notifications.refreshAuthorization() }
        // Coming back from System Settings: show the new state straight away.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await notifications.refreshAuthorization() }
        }
    }

    // MARK: Step 1: permission

    private var permissionState: SetupState {
        switch notifications.authorizationStatus {
        case .notDetermined: .todo
        case .denied: .problem
        default: .done
        }
    }

    private var permissionTitle: String {
        switch notifications.authorizationStatus {
        case .notDetermined: "Allow notifications"
        case .denied: "Notifications are blocked"
        default: "Notifications allowed"
        }
    }

    private var permissionDetail: String {
        switch notifications.authorizationStatus {
        case .notDetermined: "macOS asks once. Choose Allow."
        case .denied: "Turn on Allow Notifications for DailyOS in System Settings, then come back."
        default: "Reminders can reach you even when DailyOS is closed."
        }
    }

    // MARK: Step 2: alert style

    private var styleState: SetupState {
        guard notifications.isAuthorized else { return .waiting }
        switch notifications.alertStyle {
        case .alert: return .done
        case .banner: return .todo
        default: return .problem
        }
    }

    private var styleTitle: String {
        guard notifications.isAuthorized else { return "Keep reminders on screen" }
        switch notifications.alertStyle {
        case .alert: return "Reminders stay on screen"
        case .banner: return "Keep reminders on screen"
        default: return "DailyOS notifications are hidden"
        }
    }

    private var styleDetail: String {
        guard notifications.isAuthorized else { return "After step 1: choose Persistent, so reminders wait until you answer." }
        switch notifications.alertStyle {
        case .alert: return "Each one waits until you choose Done, Snooze or Skip."
        case .banner: return "They slide away after a few seconds now. In System Settings → Notifications → DailyOS, choose Persistent (Alerts on macOS 14)."
        default: return "Its alert style is None. In System Settings → Notifications → DailyOS, choose Persistent."
        }
    }
}

private enum SetupState { case todo, done, problem, waiting }

/// One numbered line of the notification setup, with its state and the button that does it.
private struct SetupRow<Action: View>: View {
    let number: Int
    let state: SetupState
    let title: String
    let detail: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            badge
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(title).font(.dsHeadline)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                action()
                    .buttonStyle(.borderedProminent)
                    .tint(state == .problem ? .orange : .accentColor)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.m)
        .opacity(state == .waiting ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Step \(number): \(title)")
    }

    @ViewBuilder private var badge: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(.green)
        case .problem:
            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 22)).foregroundStyle(.orange)
        case .todo, .waiting:
            Text("\(number)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(state == .todo ? Color.white : Color.secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(state == .todo ? Color.accentColor : Color.secondary.opacity(0.2)))
        }
    }
}
