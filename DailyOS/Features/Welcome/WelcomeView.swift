import SwiftUI

/// The first-launch welcome: what Dayglim does, how its popups look and what keeps them
/// coming, and a starter set of reminders.
struct WelcomeView: View {
    @Environment(AppModel.self) private var app
    @State private var step: WelcomeStep
    @State private var name = UserDefaults.standard.string(forKey: Prefs.userName) ?? ""
    @State private var chosen: Set<ReminderTemplate.ID>

    private let templates = ReminderCategory.recommendedTemplates

    /// On to begin with: popups need Dayglim running, and this is what survives a restart.
    /// Nothing is turned on until Continue.
    @State private var opensAtLogin: Bool

    init(request: WelcomeRequest) {
        _opensAtLogin = State(initialValue: LaunchAtLoginService.isEnabled
                              || !UserDefaults.standard.bool(forKey: Prefs.hasSeenWelcome))
        _step = State(initialValue: request.step)
        _chosen = State(initialValue: Set(ReminderCategory.recommendedTemplates.map(\.id)))
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .hello: HelloStep(name: $name)
                case .reminders: StarterRemindersStep(templates: templates, chosen: $chosen)
                case .notifications: PopupsStep(opensAtLogin: $opensAtLogin)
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
                    switch step {
                    case .notifications:
                        applyOpensAtLogin()
                        move(1)
                    case .reminders:
                        app.finishWelcome(name: name, templates: templates.filter { chosen.contains($0.id) })
                    default:
                        move(1)
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.app(.primary))
            }
            .buttonStyle(.app())
            .padding(.horizontal, DS.Spacing.xl)
            .padding(.vertical, DS.Spacing.m)
        }
        .frame(width: 560, height: 520)
    }

    private var primaryTitle: String {
        switch step {
        case .hello: String(localized: "Continue")
        case .notifications: String(localized: "Continue")
        case .reminders: chosen.isEmpty ? String(localized: "Start Without Reminders") : String(localized: "Start Using Dayglim")
        }
    }

    private func applyOpensAtLogin() {
        do {
            try LaunchAtLoginService.setEnabled(opensAtLogin)
        } catch {
            opensAtLogin = LaunchAtLoginService.isEnabled
            app.showToast(String(localized: "macOS didn't allow opening at login. Try again in Settings → General."))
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
                    .fill(step == current ? Color.dsInk : Color.secondary.opacity(0.3))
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
                    Text("Welcome to Dayglim")
                        .font(.largeTitle.weight(.semibold))
                    Text("Small, regular breaks for a healthier day at your Mac.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                Feature(symbol: "bell.badge", tint: .blue, title: String(localized: "Reminders that fit your day"),
                        detail: String(localized: "Water, movement, eye breaks, meals and rest. They hold while you're away or presenting, then catch up gently."))
                Feature(symbol: "checkmark.circle", tint: .green, title: String(localized: "Nothing to tick"),
                        detail: String(localized: "Reminders come and go by themselves. Habits, streaks and a weekly report are there if you want them."))
                Feature(symbol: "lock.shield", tint: .orange, title: String(localized: "Private by design"),
                        detail: String(localized: "No account and no tracking. Everything stays on this Mac, with daily backups."))
            }

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("What should Dayglim call you?")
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
                Text("A gentle set to begin with. You can change the times, or add more, at any time.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                ForEach(templates) { template in
                    Toggle(isOn: binding(for: template)) {
                        HStack(spacing: DS.Spacing.m) {
                            FriendIcon(friend: Friend(template.category)).frame(width: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(template.title).font(.dsHeadline)
                                Text(template.schedule.summary())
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

private struct PopupsStep: View {
    @Environment(AppModel.self) private var app
    @Binding var opensAtLogin: Bool
    @AppStorage(Prefs.showMenuBarItem) private var showMenuBarItem = true

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Reminders come, and leave by themselves")
                    .font(.title.weight(.semibold))
                Text("When one is due, a card comes up in the corner of your screen, over any app, and goes after 5 seconds. You don't have to press anything. If you'd like ticks and streaks, choose “Keep a report” in Settings.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: DS.Spacing.l) {
                FriendTile(friend: .water, size: 92, radius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Drink a glass of water").font(.system(size: 17, weight: .semibold))
                    Text("Point at a card and it waits, with Done and Later.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("Show Me") { app.previewPopup() }
                    .buttonStyle(.app(.primary, height: 36))
            }
            .padding(14)
            .popupSurface(cornerRadius: DS.Radius.l)

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Toggle("Open Dayglim when you log in, so reminders keep coming after a restart", isOn: $opensAtLogin)
                Toggle("Show Dayglim in the menu bar", isOn: $showMenuBarItem)
                    .onChange(of: showMenuBarItem) { _, _ in app.applyMenuBarSettings() }
                Text("Dayglim keeps reminding you with its window closed, but not after you quit it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .toggleStyle(.checkbox)
        }
    }
}
