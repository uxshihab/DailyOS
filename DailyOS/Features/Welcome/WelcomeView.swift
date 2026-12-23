import SwiftUI

/// The first-launch welcome: what DailyOS does, a starter set of reminders, and
/// notification permission. Every step can be skipped, and everything can be changed later.
struct WelcomeView: View {
    @Environment(AppModel.self) private var app
    @State private var step: WelcomeStep
    @State private var name = UserDefaults.standard.string(forKey: Prefs.userName) ?? ""
    @State private var chosen: Set<ReminderTemplate.ID>

    private let templates = ReminderCategory.recommendedTemplates

    init(request: WelcomeRequest) {
        _step = State(initialValue: request.step)
        _chosen = State(initialValue: Set(ReminderCategory.recommendedTemplates.map(\.id)))
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .hello: HelloStep(name: $name)
                case .reminders: StarterRemindersStep(templates: templates, chosen: $chosen)
                case .notifications: NotificationsStep(notifications: app.notifications)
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
                } else {
                    Button("Back") { move(-1) }
                }
                Button(primaryTitle) {
                    if step == .notifications {
                        app.finishWelcome(name: name, templates: templates.filter { chosen.contains($0.id) })
                    } else {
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
        case .reminders: chosen.isEmpty ? "Continue Without Reminders" : "Continue"
        case .notifications: "Start Using DailyOS"
        }
    }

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
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Stay on track")
                    .font(.title.weight(.semibold))
                Text("DailyOS reminds you with a notification, even when its window is closed.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .top, spacing: DS.Spacing.m) {
                Image(systemName: statusSymbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(statusTint)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text(statusTitle).font(.dsHeadline)
                    Text(statusDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    switch notifications.authorizationStatus {
                    case .notDetermined:
                        Button("Allow Notifications") { Task { _ = await notifications.requestAuthorization() } }
                            .buttonStyle(.borderedProminent)
                    case .denied:
                        Button("Open Notification Settings") { openNotificationSettings() }
                    default:
                        EmptyView()
                    }
                }
            }
            .padding(DS.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))

            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Toggle("Show DailyOS in the menu bar", isOn: $showMenuBarItem)
                    .onChange(of: showMenuBarItem) { _, _ in app.applyMenuBarSettings() }
                Toggle("Open DailyOS when you log in", isOn: $opensAtLogin)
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
    }

    private var statusSymbol: String {
        switch notifications.authorizationStatus {
        case .denied: "bell.slash"
        case .notDetermined: "bell"
        default: "bell.badge.fill"
        }
    }

    private var statusTint: Color {
        switch notifications.authorizationStatus {
        case .denied: .orange
        case .notDetermined: .accentColor
        default: .green
        }
    }

    private var statusTitle: String {
        switch notifications.authorizationStatus {
        case .denied: "Notifications are off"
        case .notDetermined: "Allow notifications"
        default: "Notifications are on"
        }
    }

    private var statusDetail: String {
        switch notifications.authorizationStatus {
        case .denied: "Reminders still appear in DailyOS while it's open. To get them otherwise, allow DailyOS in System Settings → Notifications."
        case .notDetermined: "macOS will ask once. You can change this any time in System Settings."
        default: "You're all set. Reminders arrive with their sound, and you can mark them done or snooze them right from the notification."
        }
    }

    private func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
