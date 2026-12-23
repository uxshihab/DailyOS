import SwiftUI

/// The pause choices, for any menu. Shows Resume while paused.
struct PauseMenuItems: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let text = app.pauseText {
            Section("Paused \(text)") {
                Button("Resume Reminders") { app.resumeReminders() }
            }
        } else {
            Section("Pause All Reminders") {
                ForEach(PauseOption.allCases) { option in
                    Button(option.title) { app.pauseReminders(option) }
                }
            }
        }
    }
}

/// Says that reminders are paused, and until when. Hidden otherwise.
struct PausedCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let text = app.pauseText {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.dsBrand)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Paused \(text)").font(.system(size: 13, weight: .semibold))
                    Text("No popups for now").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("Resume") { app.resumeReminders() }
                    .buttonStyle(.popup(.secondary, height: 28))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, DS.Spacing.m)
            .background(Color.dsCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.dsCardBorder))
            .accessibilityElement(children: .contain)
        }
    }
}
