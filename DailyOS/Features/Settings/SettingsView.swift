import SwiftUI
import AppKit
import UserNotifications

struct SettingsView: View {
    @Environment(AppModel.self) private var app

    // General
    @AppStorage(Prefs.userName) private var userName = ""
    // Appearance
    @AppStorage(Prefs.appearance) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(Prefs.showSidebarCounts) private var showSidebarCounts = false
    // Reminders
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @AppStorage(Prefs.notificationsEnabled) private var notificationsEnabled = true
    @AppStorage(Prefs.reminderDelivery) private var delivery = ReminderDelivery.popup.rawValue
    @AppStorage(Prefs.inAppAlerts) private var inAppAlerts = true
    // Sound
    @AppStorage(Prefs.soundsEnabled) private var soundsEnabled = true
    @AppStorage(Prefs.defaultSound) private var defaultSound = ReminderSound.glass.rawValue
    @AppStorage(Prefs.soundVolume) private var soundVolume = 0.7
    // Animation
    @AppStorage(Prefs.animationsEnabled) private var animationsEnabled = true
    @AppStorage(Prefs.defaultAnimation) private var defaultAnimation = AlertAnimation.gentle.rawValue
    // Reminder preferences
    @AppStorage(Prefs.defaultSnooze) private var defaultSnooze = 10
    @AppStorage(Prefs.defaultCategory) private var defaultCategory = ReminderCategory.hydration.rawValue
    // Quiet hours
    @AppStorage(Prefs.quietHoursEnabled) private var quietHoursEnabled = false
    @AppStorage(Prefs.quietStart) private var quietStart = 22 * 60
    @AppStorage(Prefs.quietEnd) private var quietEnd = 7 * 60

    @State private var language = AppLanguage.saved()
    /// What Dayglim was showing when it opened; a different choice needs a relaunch.
    private static let openedLanguage = AppLanguage.saved()
    @State private var launchAtLogin = false
    @State private var launchError: String?
    @State private var confirmErase = false

    var body: some View {
        Form {
            generalSection
            MenuBarSettingsSection()
            SmartTimingSettingsSection()
            BreakSettingsSection()
            if keepsReport { WeeklySummarySettingsSection() }
            WidgetsSettingsSection()
            appearanceSection
            NotificationSettingsSection(notifications: app.notifications,
                                        delivery: $delivery,
                                        notificationsEnabled: $notificationsEnabled,
                                        inAppAlerts: $inAppAlerts)
            soundSection
            animationSection
            reminderSection
            quietHoursSection
            BackupSettingsSection()
            dataSection
            UpdatesSettingsSection()
            aboutSection
        }
        .formStyle(.grouped)
        .buttonStyle(.app(height: 26))
        .toggleStyle(GreenToggleStyle())
        .navigationTitle("Settings")
        .onAppear { launchAtLogin = LaunchAtLoginService.isEnabled }
        .onChange(of: appearance) { _, _ in app.applyAppearance() }
        .onChange(of: notificationsEnabled) { _, enabled in
            if enabled { Task { await app.requestAuthorizationIfNeeded() } }
            app.scheduleNotificationRefresh()
        }
        .onChange(of: delivery) { _, _ in Task { await app.deliveryChanged() } }
        .onChange(of: soundsEnabled) { _, _ in app.scheduleNotificationRefresh() }
        .onChange(of: quietHoursEnabled) { _, _ in app.quietHoursChanged() }
        .onChange(of: quietStart) { _, _ in app.quietHoursChanged() }
        .onChange(of: quietEnd) { _, _ in app.quietHoursChanged() }
        .confirmationDialog("Erase all Dayglim data?", isPresented: $confirmErase) {
            Button("Erase All Data", role: .destructive) { app.eraseAllData() }
        } message: {
            Text("All reminders, habits and history will be permanently deleted. This can't be undone.")
        }
    }

    // MARK: Sections

    private var generalSection: some View {
        Section {
            TextField("Your name", text: $userName, prompt: Text(NSFullUserName().components(separatedBy: " ").first ?? String(localized: "Name")))
            Picker("Language", selection: $language) {
                ForEach(AppLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .onChange(of: language) { _, new in new.save() }
            if language != Self.openedLanguage {
                HStack {
                    Text("The new language shows after Dayglim reopens.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reopen Now") {
                        Relauncher.relaunch { app.showError(String(localized: "Couldn't reopen Dayglim"), $0) }
                    }
                }
            }
            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
            if let launchError {
                Label(launchError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            if LaunchAtLoginService.requiresApproval {
                HStack {
                    Text("Approve Dayglim in Login Items to finish setup.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Login Items") { LaunchAtLoginService.openSystemSettings() }
                }
            }
        } header: {
            Text("General")
        } footer: {
            Text("Launching at login keeps your notification schedule up to date.")
        }
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            Toggle("Show counts in sidebar", isOn: $showSidebarCounts)
        }
    }

    private var soundSection: some View {
        Section("Sound") {
            Toggle("Play sounds", isOn: $soundsEnabled)
            HStack {
                Picker("Default sound", selection: $defaultSound) {
                    ForEach(ReminderSound.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Button {
                    SoundService.shared.play(ReminderSound.saved(defaultSound) ?? .system, volume: soundVolume)
                } label: { Image(systemName: "play.circle") }
                .buttonStyle(.icon)
                .help("Preview sound")
            }
            .disabled(!soundsEnabled)
            LabeledContent("Volume") {
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: $soundVolume, in: 0...1)
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                }
                .frame(maxWidth: 240)
            }
            .disabled(!soundsEnabled)
        }
    }

    private var animationSection: some View {
        Section {
            Toggle("Animate cards and pictures", isOn: $animationsEnabled)
            HStack {
                Picker("Default style", selection: $defaultAnimation) {
                    ForEach(AlertAnimation.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Button("Preview") {
                    app.previewPopup(animation: AlertAnimation(rawValue: defaultAnimation) ?? .gentle)
                }
            }
            .disabled(!animationsEnabled)
        } header: {
            Text("Animation")
        } footer: {
            Text((AlertAnimation(rawValue: defaultAnimation) ?? .gentle).detail + " " + String(localized: "Reduce Motion in System Settings is always respected."))
        }
    }

    private var reminderSection: some View {
        Section("Reminder Defaults") {
            Picker("A new reminder is for", selection: Binding(
                get: { Friend(ReminderCategory(rawValue: defaultCategory) ?? .hydration) },
                set: { defaultCategory = $0.category.rawValue })) {
                ForEach(Friend.allCases) { Text($0.title).tag($0) }
            }
            Picker("Later means after", selection: $defaultSnooze) {
                ForEach(ReminderDraft.snoozeOptions, id: \.self) { Text(Formatters.duration(minutes: $0)).tag($0) }
            }
        }
    }

    private var quietHoursSection: some View {
        Section {
            Toggle("Quiet hours", isOn: $quietHoursEnabled)
            DatePicker("From", selection: $quietStart.asTime, displayedComponents: .hourAndMinute)
                .disabled(!quietHoursEnabled)
            DatePicker("Until", selection: $quietEnd.asTime, displayedComponents: .hourAndMinute)
                .disabled(!quietHoursEnabled)
            if quietHoursEnabled, let text = app.quietText {
                Label("\(text). Nothing pops up now.", systemImage: "moon.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("Quiet Hours")
        } footer: {
            Text("No notifications are delivered during quiet hours. Reminders still appear in your timeline.")
        }
    }

    private var dataSection: some View {
        Section("Data") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recommended reminders")
                    Text("Adds a gentle starter set for water, eyes, movement, lunch, breathing and wind-down.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Add") { app.addRecommendedReminders() }
            }
            #if DEBUG
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sample data")
                    Text("Development builds only: adds four weeks of example history.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Load") { app.loadSampleData() }
            }
            #endif
            HStack {
                Text("Erase all data")
                Spacer()
                Button("Erase…", role: .destructive) { confirmErase = true }
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
            LabeledContent("Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")
        }
    }

    // MARK: Helpers

    private func setLaunchAtLogin(_ enabled: Bool) {
        guard enabled != LaunchAtLoginService.isEnabled else { return }
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            launchError = nil
        } catch {
            launchError = String(localized: "Couldn't update the login item: \(error.localizedDescription)")
            launchAtLogin = LaunchAtLoginService.isEnabled
        }
    }
}

/// One of a few large boxes to choose from.
private struct ChoiceBox<Content: View>: View {
    let isOn: Bool
    let padding: CGFloat
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: action) {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(shape.fill(isOn ? Color.dsSoft() : Color.dsSubtleFill))
                .overlay(shape.strokeBorder(isOn ? Color.dsInk : Color.dsCardBorder, lineWidth: isOn ? 2 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A reminder card, made as small as its space. It's a picture: its buttons can't be pressed or read aloud.
private struct CardPicture: View {
    let style: CardStyle

    var body: some View {
        GeometryReader { space in
            let card = PopupCard(occurrence: .now, title: String(localized: "Drink a glass of water"), body: String(localized: "Small sips add up."),
                                 category: .hydration, animation: .none, isPreview: true)
            ReminderPopupCard(card: card, style: style, isPicture: true)
                .fixedSize()
                .scaleEffect(min(space.size.width / 412, space.size.height / 246))
                .frame(width: space.size.width, height: space.size.height)
        }
        .frame(height: 122)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// How reminders reach you: Dayglim's own popup, or macOS notifications and their permission.
private struct NotificationSettingsSection: View {
    @ObservedObject var notifications: NotificationService
    @Binding var delivery: String
    @Binding var notificationsEnabled: Bool
    @Binding var inAppAlerts: Bool
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.popupCorner) private var popupCorner = PopupCorner.topRight.rawValue
    @AppStorage(Prefs.popupSize) private var popupSize = PopupSize.regular.rawValue
    @AppStorage(Prefs.popupStyle) private var popupStyle = CardStyle.scene.rawValue
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @AppStorage(Prefs.cardSeconds) private var cardSeconds = 5

    private var alertStyleText: String {
        guard notifications.isAuthorized else { return String(localized: "Not allowed yet") }
        switch notifications.alertStyle {
        case .alert: return String(localized: "Persistent")
        case .banner: return String(localized: "Temporary (banners)")
        default: return String(localized: "None: reminders are hidden")
        }
    }

    var body: some View {
        Section {
            HStack(alignment: .top, spacing: DS.Spacing.m) {
                way(false, String(localized: "Just remind me"),
                    String(localized: "The card comes, acts it out and leaves. You never have to press anything, and nothing is counted."))
                way(true, String(localized: "Keep a report"),
                    String(localized: "The card has Done and Later. You get ticks, streaks and the Report page. No answer is left blank."))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
            Toggle("Show reminders when they're due", isOn: $notificationsEnabled)
            Picker("Show them as", selection: $delivery) {
                ForEach(ReminderDelivery.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .disabled(!notificationsEnabled)
            if delivery == ReminderDelivery.system.rawValue { systemOptions } else { popupOptions }
            HStack {
                Text(status).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(usesPopups ? String(localized: "Show a Sample") : String(localized: "Send Test Notification")) { Task { await app.sendTestNotification() } }
                    .disabled(!usesPopups && notifications.authorizationStatus == .denied)
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text(usesPopups
                 ? String(localized: "Cards float in a corner of the screen, over any app. They need no permission, but Dayglim has to be running: closing its window is fine, quitting isn't. They also appear during a Focus.")
                 : String(localized: "Dayglim schedules the next week of reminders with macOS and refreshes the schedule whenever it opens, wakes or a new day starts."))
        }
        .task { await notifications.refreshAuthorization() }
    }

    private var usesPopups: Bool { delivery == ReminderDelivery.popup.rawValue }

    private var status: String {
        if !notificationsEnabled { return String(localized: "Reminders are off") }
        return usesPopups ? app.popupStatus : String(localized: "\(notifications.pendingCount) notifications scheduled")
    }

    /// One of the two ways reminders can behave.
    private func way(_ report: Bool, _ title: String, _ detail: String) -> some View {
        let isOn = keepsReport == report
        return ChoiceBox(isOn: isOn, padding: 14) {
            keepsReport = report
            app.scheduleNotificationRefresh()
            app.menuBar?.refresh()
        } content: {
            VStack(alignment: .leading, spacing: 7) {
                Label(title, systemImage: isOn ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isOn ? Color.dsInk : Color.primary)
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
        }
    }

    /// One of the looks a card can have, as a small copy of the real thing. Choosing it shows a sample.
    private func design(_ style: CardStyle) -> some View {
        let isOn = popupStyle == style.rawValue
        return ChoiceBox(isOn: isOn, padding: 11) {
            popupStyle = style.rawValue
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                CardPicture(style: style)
                Label(style.title, systemImage: isOn ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isOn ? Color.dsInk : Color.primary)
            }
        }
    }

    private var stayChoices: [Int] { Set(CardStay.options + [cardSeconds]).sorted() }

    private var popupOptions: some View {
        Group {
            Picker(selection: $cardSeconds) {
                ForEach(stayChoices, id: \.self) { Text("\($0) seconds").tag($0) }
            } label: {
                Text("The card stays for")
                Text("Point at it and it waits. A reminder can also be set to wait until you answer.")
            }
            VStack(alignment: .leading, spacing: 9) {
                Text("Card design")
                HStack(alignment: .top, spacing: DS.Spacing.m) {
                    ForEach(CardStyle.allCases) { design($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            Picker("Position", selection: $popupCorner) {
                ForEach(PopupCorner.allCases) { Text($0.title).tag($0.rawValue) }
            }
            Picker("Size", selection: $popupSize) {
                ForEach(PopupSize.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
        }
        .disabled(!notificationsEnabled)
        .onChange(of: popupCorner) { _, _ in app.popupLayoutChanged() }
        .onChange(of: popupSize) { _, _ in app.popupLayoutChanged() }
        .onChange(of: popupStyle) { _, _ in app.popupLayoutChanged() }
    }

    @ViewBuilder private var systemOptions: some View {
            LabeledContent("Permission") {
                HStack(spacing: DS.Spacing.s) {
                    Circle().fill(statusColor).frame(width: 8, height: 8)
                    Text(statusText).foregroundStyle(.secondary)
                    switch notifications.authorizationStatus {
                    case .notDetermined:
                        Button("Allow…") { Task { await app.allowNotifications() } }
                    case .denied:
                        Button("Open System Settings") { NotificationService.openSystemSettings() }
                    default:
                        EmptyView()
                    }
                }
            }
            Toggle("Use the popup while Dayglim is in front", isOn: $inAppAlerts)
            LabeledContent {
                HStack(spacing: DS.Spacing.s) {
                    Circle().fill(notifications.alertStyle == .alert ? Color.green : Color.orange).frame(width: 8, height: 8)
                    Text(alertStyleText).foregroundStyle(.secondary)
                    if notifications.isAuthorized && notifications.alertStyle != .alert {
                        Button("Change…") { NotificationService.openSystemSettings() }
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Alert style")
                    Text("Persistent keeps each reminder on screen until you choose Done, Snooze or Skip (under Options).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
    }

    private var statusText: String {
        switch notifications.authorizationStatus {
        case .authorized: String(localized: "Allowed")
        case .provisional: String(localized: "Delivered quietly")
        case .denied: String(localized: "Not allowed")
        case .notDetermined: String(localized: "Not requested")
        @unknown default: String(localized: "Unknown")
        }
    }

    private var statusColor: Color {
        switch notifications.authorizationStatus {
        case .authorized, .provisional: .green
        case .denied: .red
        default: .orange
        }
    }
}

#Preview {
    SettingsView()
        .previewEnvironment()
        .frame(width: 640, height: 800)
}
