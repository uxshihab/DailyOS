import SwiftUI

/// Shows what's stopping reminders from reaching the user, with the one button that fixes
/// it. Hidden when everything is ready (and for the banners tip, once dismissed).
struct NotificationHealthCard: View {
    enum Style { case card, compact }

    @Environment(AppModel.self) private var app
    @ObservedObject var notifications: NotificationService
    var style: Style = .card
    /// The menu bar panel only shows problems that stop reminders altogether.
    var blockingOnly = false
    @AppStorage(Prefs.notificationsEnabled) private var enabledInApp = true
    @AppStorage(Prefs.reminderDelivery) private var delivery = ReminderDelivery.popup.rawValue
    @AppStorage(Prefs.dismissedBannerTip) private var dismissedBannerTip = false

    var body: some View {
        let health = NotificationHealth.evaluate(delivery: ReminderDelivery(rawValue: delivery) ?? .popup,
                                                 status: notifications.authorizationStatus,
                                                 alertStyle: notifications.alertStyle, enabledInApp: enabledInApp)
        Group {
            if shows(health) { content(health) }
        }
        .task { await notifications.refreshAuthorization() }
    }

    private func shows(_ health: NotificationHealth) -> Bool {
        switch health {
        case .ready: false
        case .banners: !blockingOnly && !dismissedBannerTip
        default: true
        }
    }

    private func content(_ health: NotificationHealth) -> some View {
        let tint: Color = health.isBlocking ? .orange : .accentColor
        return HStack(alignment: .top, spacing: DS.Spacing.m) {
            Image(systemName: health.symbol)
                .font(.system(size: style == .card ? 18 : 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: style == .card ? 28 : 22)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(health.title)
                    .font(style == .card ? .dsHeadline : .system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(style == .card ? health.detail : String(localized: "For now, reminders only show inside DailyOS."))
                    .font(style == .card ? .callout : .caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Spacing.s) {
                    if let action = health.actionTitle {
                        Button(action) { Task { await app.fixNotifications(health) } }
                            .buttonStyle(.popup(.primary, height: style == .card ? 32 : 28))
                    }
                    if health == .banners {
                        Button("Not Now") { dismissedBannerTip = true }
                            .buttonStyle(.popup(.quiet))
                    }
                }
                .padding(.top, DS.Spacing.xs)
            }
            Spacer(minLength: 0)
        }
        .padding(style == .card ? DS.Spacing.l : DS.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(health.isBlocking ? .warning : .brand)
        .accessibilityElement(children: .contain)
    }
}
