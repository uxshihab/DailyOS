import SwiftUI

/// Settings → Updates.
struct UpdatesSettingsSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.automaticUpdateChecks) private var automaticChecks = true

    var body: some View {
        Section {
            Toggle("Check for updates automatically", isOn: $automaticChecks)
            HStack {
                Text(status)
                    .foregroundStyle(.secondary)
                Spacer()
                if app.isCheckingForUpdates { ProgressView().controlSize(.small) }
                if let release = app.availableUpdate {
                    Button("Update…") { app.showUpdate(release, activating: true) }
                } else {
                    Button("Check Now") { Task { await app.checkForUpdates() } }
                        .disabled(app.isCheckingForUpdates)
                }
            }
        } header: {
            Text("Updates")
        } footer: {
            Text("DailyOS asks GitHub for its newest version when it opens and every few hours. Nothing about you or your data is sent.")
        }
    }

    private var status: String {
        if let release = app.availableUpdate { return String(localized: "\(release.name ?? release.tag) is available") }
        // Read after `isCheckingForUpdates` changes, which redraws this row.
        guard !app.isCheckingForUpdates, let last = app.lastUpdateCheck else { return String(localized: "Version \(Bundle.main.shortVersion)") }
        return String(localized: "Version \(Bundle.main.shortVersion). Last checked \(last.formatted(date: .abbreviated, time: .shortened))")
    }
}
