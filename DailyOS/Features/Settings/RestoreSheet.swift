import SwiftUI

/// Shows what a backup contains and exactly what restoring it will do, before anything
/// changes.
struct RestoreSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let request: RestoreRequest

    @State private var options = RestoreOptions()
    @State private var confirmReplace = false

    private var archive: BackupArchive { request.archive }

    var body: some View {
        let existing = app.backupService.existingKeys()
        let plan = RestorePlan.make(archive: archive, existing: existing, options: options)

        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(Color.dsLink)
                    .frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.dsLink.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Restore from Backup")
                        .font(.title3.weight(.semibold))
                    Text(request.sourceName)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Grid(alignment: .leading, horizontalSpacing: DS.Spacing.l, verticalSpacing: 6) {
                row(String(localized: "Made"), archive.created.formatted(date: .abbreviated, time: .shortened) + String(localized: " · DailyOS \(archive.appVersion)"))
                row(String(localized: "Reminders"), Formatters.number(archive.reminders.count))
                row(String(localized: "Habits"), Formatters.number(archive.habits.count))
                row(String(localized: "History"), historyText)
            }
            .padding(DS.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Picker("How to restore", selection: $options.mode) {
                    Text("Add what's missing. Keeps everything you have now.").tag(RestoreMode.merge)
                    Text("Replace all data with this backup.").tag(RestoreMode.replace)
                }
                .pickerStyle(.radioGroup)
                Toggle("Include history (\(archive.historyCount) entries)", isOn: $options.includeHistory)
                    .disabled(archive.historyCount == 0)
                Toggle("Include settings", isOn: $options.includeSettings)
                    .disabled(archive.preferences.isEmpty)
            }

            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.summary(existing: existing))
                    if options.mode == .replace, existing.reminderCount + existing.habitCount > 0 {
                        Text("Your current data is saved as a backup first, so you can go back.")
                            .foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: options.mode == .replace ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(options.mode == .replace ? Color.orange : Color.dsLink)
            }
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(options.mode == .replace ? String(localized: "Replace…") : String(localized: "Restore")) {
                    if options.mode == .replace {
                        confirmReplace = true
                    } else if app.restore(archive, options: options) {
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.app(.primary))
                .disabled(plan.isEmpty)
            }
            .buttonStyle(.app())
        }
        .padding(DS.Spacing.xl)
        .frame(width: 480)
        .confirmationDialog("Replace all DailyOS data with this backup?", isPresented: $confirmReplace) {
            Button("Replace All Data", role: .destructive) {
                if app.restore(archive, options: options) { dismiss() }
            }
        } message: {
            Text("Your current reminders, habits and history are saved as a backup first, in Settings → Backup & Export → Automatic Backups.")
        }
    }

    private var historyText: String {
        guard let range = archive.historyRange else { return String(localized: "None") }
        let first = range.lowerBound.formatted(date: .abbreviated, time: .omitted)
        let last = range.upperBound.formatted(date: .abbreviated, time: .omitted)
        return String(localized: "\(archive.historyCount) entries, \(first == last ? first : "\(first) – \(last)")")
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value)
        }
    }
}
