import AppKit
import SwiftUI

/// Settings → Siri & Shortcuts: the phrases and actions DailyOS offers. In a build signed with
/// an Apple developer team it covers widgets too; elsewhere they can't work, so nothing is said.
struct WidgetsSettingsSection: View {
    @Environment(AppModel.self) private var app

    private static let phrases = [
        "What's next in DailyOS",
        "Complete my next reminder in DailyOS",
        "Log Hydration in DailyOS",
        "Log <habit> in DailyOS",
        "Snooze my next reminder in DailyOS",
        "Pause my DailyOS reminders",
        "How am I doing in DailyOS",
    ]

    private var hasWidgets: Bool { app.widgets?.isAvailable == true }

    var body: some View {
        Section {
            if hasWidgets {
                LabeledContent("Desktop widgets") {
                    Label("Ready", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                Text("Right-click the desktop and choose Edit Widgets, or open Notification Center and click Edit Widgets, then add **Today** or **Habits**. Click Done on a reminder or a habit right in the widget.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Ask Siri, or find these actions in the Shortcuts app:")
                ForEach(Self.phrases, id: \.self) { phrase in
                    Label("“\(phrase)”", systemImage: "waveform")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)

            HStack {
                Button("Open Shortcuts") { open("shortcuts://") }
                Button("Copy Today Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(DeepLink.today.url.absoluteString, forType: .string)
                    app.showToast(String(localized: "Copied dailyos://today"))
                }
                .help("dailyos:// links open DailyOS at a section: today, habits, schedule, insights, settings, new-reminder")
            }
        } header: {
            Text(hasWidgets ? String(localized: "Widgets & Shortcuts") : String(localized: "Siri & Shortcuts"))
        } footer: {
            Text("Shortcuts actions run inside DailyOS on this Mac. Nothing leaves your Mac.")
        }
    }

    private func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }
}
