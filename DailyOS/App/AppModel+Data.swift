import AppKit
import OSLog
import UniformTypeIdentifiers

extension UTType {
    /// `.dayglimbackup`: JSON, declared in the app's Info.plist.
    static let dayglimBackup = UTType(exportedAs: "com.dayglim.backup", conformingTo: .json)
    /// The same under the name it had before 1.3.0.
    static let dailyOSBackup = UTType(exportedAs: "com.dailyos.backup", conformingTo: .json)
}

/// A backup chosen for restoring, shown in the restore sheet.
struct RestoreRequest: Identifiable {
    let id = UUID()
    let archive: BackupArchive
    let sourceName: String
}

enum HistoryKind {
    case reminders, habits

    var fileLabel: String { self == .reminders ? String(localized: "Reminder History") : String(localized: "Habit History") }
}

private let dataLogger = Logger(subsystem: "com.dailyos.DailyOS", category: "Data")

/// Backups, restore and history export.
extension AppModel {
    var backupService: BackupService { BackupService(context: container.mainContext) }

    func makeBackup(now: Date = Date()) -> BackupArchive {
        backupService.makeArchive(preferences: Prefs.exportable(from: .standard), now: now)
    }

    // MARK: Back up and export

    /// Asks where to save, then writes a full backup there.
    func backUpToFile() {
        let panel = NSSavePanel()
        panel.title = String(localized: "Back Up Dayglim")
        panel.message = String(localized: "Saves every reminder, habit, history entry and setting in one file.")
        panel.nameFieldStringValue = "Dayglim Backup \(HistoryCSV.date(Date(), .current)).\(BackupArchive.fileExtension)"
        panel.allowedContentTypes = [.dayglimBackup]
        panel.canCreateDirectories = true
        present(panel) { [weak self] url in
            guard let self else { return }
            do {
                try self.makeBackup().encoded().write(to: url, options: .atomic)
                self.showToast(String(localized: "Backup saved"))
            } catch {
                self.showError(String(localized: "Couldn't save the backup"), error)
            }
        }
    }

    func exportHistory(_ kind: HistoryKind, range: ExportRange, now: Date = Date()) {
        let calendar = Calendar.current
        let archive = makeBackup(now: now)
        let start = range.start(endingAt: now, calendar: calendar)
        let csv = kind == .reminders
            ? HistoryCSV.reminders(archive.logs, from: start, through: now, calendar: calendar)
            : HistoryCSV.habits(archive.habitEntries, habits: archive.habits, from: start, through: now, calendar: calendar)
        let panel = NSSavePanel()
        panel.title = String(localized: "Export \(kind.fileLabel)")
        panel.message = String(localized: "\(range.title), as a spreadsheet (CSV) for Numbers, Excel or Google Sheets.")
        panel.nameFieldStringValue = "Dayglim \(kind.fileLabel) \(HistoryCSV.date(now, calendar)).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        present(panel) { [weak self] url in
            do {
                try Data(csv.utf8).write(to: url, options: .atomic)
                self?.showToast(String(localized: "\(kind.fileLabel) exported"))
            } catch {
                self?.showError(String(localized: "Couldn't export the history"), error)
            }
        }
    }

    // MARK: Restore

    /// Asks for a backup file, reads it and shows the restore sheet.
    func chooseBackupToRestore() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Restore from Backup")
        panel.message = String(localized: "Choose a Dayglim backup. You'll see what it contains before anything changes.")
        panel.allowedContentTypes = [.dayglimBackup, .dailyOSBackup, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        present(panel) { [weak self] url in self?.openBackup(at: url) }
    }

    func openBackup(at url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let archive = try BackupArchive.decode(try Data(contentsOf: url))
            showMainWindow(selecting: selection)
            restoreRequest = RestoreRequest(archive: archive, sourceName: url.lastPathComponent)
        } catch {
            showError(String(localized: "Couldn't open “\(url.lastPathComponent)”"), error)
        }
    }

    /// Restores a backup. Before replacing everything, the current data is saved as a
    /// safety backup, so a restore can always be undone.
    @discardableResult
    func restore(_ archive: BackupArchive, options: RestoreOptions) -> Bool {
        let service = backupService
        let plan = RestorePlan.make(archive: archive, existing: service.existingKeys(), options: options)
        if plan.erasesExisting, service.hasData, !isDemo {
            guard writeSafetyBackup() else {
                showError(String(localized: "Restore cancelled"), BackupError.damaged,
                          detail: String(localized: "Dayglim couldn't save a copy of your current data first, so nothing was changed."))
                return false
            }
        }
        do {
            try service.apply(plan)
        } catch {
            showError(String(localized: "Couldn't restore the backup"), error)
            return false
        }
        if !plan.preferences.isEmpty {
            Prefs.apply(plan.preferences)
            // A backup from before reports could be turned off, with answers in it, is from someone who kept one.
            if plan.preferences[Prefs.keepReport] == nil, !plan.logs.isEmpty {
                UserDefaults.standard.set(true, forKey: Prefs.keepReport)
            }
            applyAppearance()
            applyMenuBarSettings()
            applyShortcut()
            applySmartTimingSettings()
            popups.apply(Prefs.popupLayout())
        }
        if plan.erasesExisting { Task { await notifications.removeAllPending() } }
        scheduleNotificationRefresh()
        menuBar?.refresh()
        widgets?.scheduleRefresh()
        habitsChanged()
        showToast(plan.isEmpty ? String(localized: "Nothing new to restore") : String(localized: "Backup restored"))
        return true
    }

    // MARK: Automatic backups

    var backupsFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("DailyOS/Backups", isDirectory: true)
    }

    /// Daily backups, newest first.
    func automaticBackups() -> [(url: URL, day: Date)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: backupsFolder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { url in AutoBackup.day(ofDailyFile: url.lastPathComponent).map { (url, $0) } }
            .sorted { $0.day > $1.day }
    }

    /// Writes today's backup if there isn't one yet, then prunes old ones.
    func runAutomaticBackupIfDue(now: Date = Date()) {
        guard !isPreview, !isDemo, UserDefaults.standard.bool(forKey: Prefs.automaticBackups) else { return }
        let fileManager = FileManager.default
        let names = (try? fileManager.contentsOfDirectory(atPath: backupsFolder.path)) ?? []
        guard AutoBackup.isDue(existing: names, now: now), backupService.hasData else { return }
        do {
            try fileManager.createDirectory(at: backupsFolder, withIntermediateDirectories: true)
            let url = backupsFolder.appendingPathComponent(AutoBackup.dailyFileName(for: now))
            try makeBackup(now: now).encoded().write(to: url, options: .atomic)
            pruneBackups()
        } catch {
            dataLogger.error("Automatic backup failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func revealBackupsInFinder() {
        try? FileManager.default.createDirectory(at: backupsFolder, withIntermediateDirectories: true)
        if let latest = automaticBackups().first {
            NSWorkspace.shared.activateFileViewerSelecting([latest.url])
        } else {
            NSWorkspace.shared.open(backupsFolder)
        }
    }

    private func writeSafetyBackup() -> Bool {
        do {
            try FileManager.default.createDirectory(at: backupsFolder, withIntermediateDirectories: true)
            let url = backupsFolder.appendingPathComponent(AutoBackup.safetyFileName(for: Date()))
            try makeBackup().encoded().write(to: url, options: .atomic)
            pruneBackups()
            return true
        } catch {
            dataLogger.error("Safety backup failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func pruneBackups() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: backupsFolder.path)) ?? []
        for name in AutoBackup.filesToDelete(names) {
            try? FileManager.default.removeItem(at: backupsFolder.appendingPathComponent(name))
        }
    }

    // MARK: Panels and errors

    /// Shows a save or open panel on the main window (or on its own), then calls back
    /// with the chosen file.
    private func present(_ panel: NSSavePanel, then handle: @escaping (URL) -> Void) {
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            handle(url)
        }
        NSApp.activate()
        if let window = mainWindow, window.isVisible, window.attachedSheet == nil {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }

    func showError(_ title: String, _ error: Error, detail: String? = nil) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        let localized = error as? LocalizedError
        alert.informativeText = detail ?? [localized?.errorDescription ?? error.localizedDescription,
                                           localized?.recoverySuggestion].compactMap { $0 }.joined(separator: " ")
        if let window = mainWindow, window.isVisible, window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
