import SwiftUI

/// Settings → Backup & Export: back up and restore, automatic daily backups, and history
/// as spreadsheets.
struct BackupSettingsSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.automaticBackups) private var automaticBackups = true
    @AppStorage(Prefs.exportRange) private var exportRange = ExportRange.month.rawValue
    @State private var backups: [(url: URL, day: Date)] = []

    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Backup")
                    Text("One file with every reminder, habit, history entry and setting.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Back Up Now…") { app.backUpToFile() }
                Button("Restore…") { app.chooseBackupToRestore() }
            }

            Toggle(isOn: $automaticBackups) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Back up automatically every day")
                    Text(lastBackupText)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .onChange(of: automaticBackups) { _, enabled in
                if enabled {
                    app.runAutomaticBackupIfDue()
                    reload()
                }
            }

            HStack {
                Text("Automatic backups")
                Spacer()
                Menu("Restore") {
                    if backups.isEmpty {
                        Text("No automatic backups yet")
                    }
                    ForEach(backups, id: \.url) { backup in
                        Button(backup.day.formatted(date: .complete, time: .omitted)) { app.openBackup(at: backup.url) }
                    }
                }
                .fixedSize()
                .disabled(backups.isEmpty)
                Button("Show in Finder") { app.revealBackupsInFinder() }
            }

            Picker("History to export", selection: $exportRange) {
                ForEach(ExportRange.allCases) { Text($0.title).tag($0.rawValue) }
            }
            HStack {
                Text("Export as spreadsheet (CSV)")
                Spacer()
                Button("Reminder History…") { app.exportHistory(.reminders, range: range) }
                Button("Habit History…") { app.exportHistory(.habits, range: range) }
            }
        } header: {
            Text("Backup & Export")
        } footer: {
            Text("Automatic backups keep the last \(AutoBackup.keepDaily) days in DailyOS's own folder on this Mac. Restoring shows what a backup contains before anything changes.")
        }
        .onAppear(perform: reload)
    }

    private var range: ExportRange { ExportRange(rawValue: exportRange) ?? .month }

    private var lastBackupText: String {
        guard automaticBackups else { return String(localized: "Off") }
        guard let latest = backups.first else { return String(localized: "The first one is made once you have reminders or habits.") }
        let calendar = Calendar.current
        if calendar.isDateInToday(latest.day) { return String(localized: "Last backup: today") }
        if calendar.isDateInYesterday(latest.day) { return String(localized: "Last backup: yesterday") }
        return String(localized: "Last backup: \(latest.day.formatted(date: .abbreviated, time: .omitted))")
    }

    private func reload() {
        backups = app.automaticBackups()
    }
}
