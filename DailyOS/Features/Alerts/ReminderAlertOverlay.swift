import SwiftUI

/// Animated in-app alert shown at the top of the window when a reminder fires while
/// DailyOS is frontmost (the system banner is suppressed in that case).
struct ReminderAlertOverlay: View {
    let alert: ReminderAlert

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce = 0

    private var reminder: Reminder { alert.reminder }

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            Image(systemName: reminder.category.symbolName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(reminder.category.color)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(reminder.category.color.opacity(0.15)))
                .symbolEffect(.pulse, options: .repeating, isActive: alert.animation == .pulse && !reduceMotion)
                .symbolEffect(.bounce, value: bounce)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(reminder.category.title.uppercased())
                        .font(.dsCaption)
                        .foregroundStyle(reminder.category.color)
                    Spacer()
                    Text(alert.isPreview ? "Preview" : Formatters.time(alert.occurrence))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(reminder.title).font(.system(size: 14, weight: .semibold))
                Text(reminder.notificationBody)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Spacing.s) {
                    Spacer()
                    Button("Dismiss") { close() }
                        .keyboardShortcut(.cancelAction)
                        .help("Close this alert. The reminder stays due on Today.")
                    Button("Skip") {
                        if !alert.isPreview { app.skip(reminder, occurrence: alert.occurrence) }
                        close()
                    }
                    Button("Snooze \(Formatters.duration(minutes: reminder.snoozeMinutes))") {
                        if !alert.isPreview { app.snooze(reminder, occurrence: alert.occurrence) }
                        close()
                    }
                    Button("Done") {
                        if !alert.isPreview { app.complete(reminder, occurrence: alert.occurrence) }
                        close()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(reminder.category.color)
                }
                .controlSize(.regular)
                .padding(.top, DS.Spacing.xs)
            }
        }
        .padding(DS.Spacing.l)
        .frame(width: 440)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.dsCardBorder))
        .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
        .padding(.top, DS.Spacing.l)
        .onAppear { if alert.animation == .bounce && !reduceMotion { bounce += 1 } }
        .task(id: alert.id) {
            // Auto-dismiss after a minute; the notification stays in Notification Center.
            try? await Task.sleep(for: .seconds(60))
            if !Task.isCancelled, app.activeAlert?.id == alert.id { close() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reminder: \(reminder.title)")
    }

    private func close() {
        withAnimation(alert.animation.animation(reduceMotion: reduceMotion)) {
            app.dismissAlert()
        }
    }
}
