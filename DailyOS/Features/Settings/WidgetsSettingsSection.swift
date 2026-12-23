import AppKit
import SwiftUI

/// Settings → Widgets & Shortcuts: whether widgets are available in this build, and the
/// Siri phrases and Shortcuts actions DailyOS offers.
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

    var body: some View {
        Section {
            if app.widgets?.isAvailable == true {
                LabeledContent("Widgets") {
                    Label("Ready", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                Text("Right-click the desktop and choose Edit Widgets, or open Notification Center and click Edit Widgets, then add **Today** or **Habits**. Click Done on a reminder or a habit right in the widget.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Widgets") {
                    Label("Unavailable in this build", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Text("Widgets share data with DailyOS through an App Group, which needs the app signed with your team. In Xcode, select the DailyOS project, then for both the **DailyOS** and **DailyOSWidgets** targets open Signing & Capabilities and choose your team (a free Apple ID works). Then build and run again.")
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
            Text("Widgets & Shortcuts")
        } footer: {
            Text("Shortcuts actions run inside DailyOS on this Mac. Nothing leaves your Mac.")
        }
    }

    private func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }
}
