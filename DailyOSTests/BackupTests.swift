import XCTest
@testable import DailyOS

final class BackupArchiveTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let water = UUID(), stretch = UUID(), walk = UUID(), read = UUID()

    private func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        TestCalendar.date(2026, 12, day, hour, minute)
    }

    private func reminder(_ id: UUID, _ title: String, category: String = "hydration") -> ReminderRecord {
        ReminderRecord(uuid: id, title: title, notes: "", category: category, repeatKind: "daily", startDate: at(1),
                       hour: 9, minute: 0, weekdays: [1, 2, 3, 4, 5, 6, 7], intervalMinutes: 60,
                       windowStartMinutes: 540, windowEndMinutes: 1080, isEnabled: true, snoozeMinutes: 10,
                       sound: "glass", animation: "gentle", createdAt: at(1), updatedAt: at(2))
    }

    private func log(_ id: UUID, _ title: String, _ date: Date, _ status: String = "completed",
                     category: String = "hydration") -> LogRecord {
        LogRecord(uuid: UUID(), reminderUUID: id, title: title, category: category, occurrence: date,
                  status: status, loggedAt: date.addingTimeInterval(120), snoozedUntil: nil)
    }

    private func habit(_ id: UUID, _ name: String, target: Int = 1, unit: String = "") -> HabitRecord {
        HabitRecord(uuid: id, name: name, symbolName: "figure.walk", color: "green", targetCount: target, unit: unit,
                    weekdays: [1, 2, 3, 4, 5, 6, 7], createdAt: at(1), sortOrder: 0, isArchived: false)
    }

    private func archive() -> BackupArchive {
        BackupArchive(created: at(21, 9), appVersion: "1.0",
                      reminders: [reminder(water, "Drink water"), reminder(stretch, "Stretch", category: "physicalHealth")],
                      logs: [log(water, "Drink water", at(20, 9)), log(stretch, "Stretch", at(20, 10), "skipped", category: "physicalHealth"),
                             log(water, "Drink water", at(21, 9), "snoozed")],
                      habits: [habit(walk, "Walk"), habit(read, "Read", target: 20, unit: "pages")],
                      habitEntries: [HabitEntryRecord(habitUUID: walk, day: at(20), count: 1),
                                     HabitEntryRecord(habitUUID: read, day: at(20), count: 12),
                                     HabitEntryRecord(habitUUID: read, day: at(21), count: 20)],
                      preferences: ["userName": .string("Sam"), "soundVolume": .double(0.5), "defaultSnooze": .int(15)])
    }

    func testRoundTripAndSummary() throws {
        let original = archive()
        let data = try original.encoded()
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"format\" : \"DailyOS Backup\""))
        XCTAssertEqual(try BackupArchive.decode(data), original)
        XCTAssertEqual(original.historyCount, 6)
        XCTAssertEqual(original.historyRange, at(20)...at(21, 9))
    }

    func testDecodeErrors() throws {
        XCTAssertThrowsError(try BackupArchive.decode(Data("{\"name\": \"x\"}".utf8))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
        XCTAssertThrowsError(try BackupArchive.decode(Data("not json".utf8))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
        XCTAssertThrowsError(try BackupArchive.decode(Data("{\"format\": \"DailyOS Backup\", \"version\": 9}".utf8))) {
            XCTAssertEqual($0 as? BackupError, .newerVersion(9))
        }
        XCTAssertThrowsError(try BackupArchive.decode(Data("{\"format\": \"DailyOS Backup\", \"version\": 1, \"reminders\": 3}".utf8))) {
            XCTAssertEqual($0 as? BackupError, .damaged)
        }
    }

    func testPreferenceValuesDecodeByType() throws {
        let json = Data("{\"a\": true, \"b\": 3, \"c\": 0.25, \"d\": \"x\"}".utf8)
        let values = try JSONDecoder().decode([String: PreferenceValue].self, from: json)
        XCTAssertEqual(values, ["a": .bool(true), "b": .int(3), "c": .double(0.25), "d": .string("x")])
    }

    func testPrefsExportAndApply() {
        let store = UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")!
        Prefs.register(in: store)
        store.set("Alex", forKey: Prefs.userName)
        let exported = Prefs.exportable(from: store)
        XCTAssertEqual(exported[Prefs.userName], .string("Alex"))
        XCTAssertEqual(exported[Prefs.defaultSnooze], .int(10))
        XCTAssertEqual(exported[Prefs.soundVolume], .double(0.7))
        XCTAssertEqual(exported[Prefs.notificationsEnabled], .bool(true))
        XCTAssertEqual(exported.count, Prefs.defaults.count)

        let applied = Prefs.apply([Prefs.userName: .string("Sam"), Prefs.soundVolume: .int(1),
                                   Prefs.defaultSnooze: .string("oops"), "unknownKey": .bool(true)], to: store)
        XCTAssertEqual(applied, 2, "Wrong types and unknown keys are ignored")
        XCTAssertEqual(store.string(forKey: Prefs.userName), "Sam")
        XCTAssertEqual(store.double(forKey: Prefs.soundVolume), 1.0)
        XCTAssertEqual(store.integer(forKey: Prefs.defaultSnooze), 10)
    }

    // MARK: Restore plans

    func testReplaceRestoresEverything() {
        let existing = ExistingKeys(reminderIDs: [water, UUID()], habitIDs: [walk], logKeys: [], entryKeys: [])
        let plan = RestorePlan.make(archive: archive(), existing: existing,
                                    options: RestoreOptions(mode: .replace, includeHistory: true, includeSettings: true),
                                    calendar: calendar)
        XCTAssertTrue(plan.erasesExisting)
        XCTAssertEqual(plan.reminders.count, 2)
        XCTAssertEqual(plan.habits.count, 2)
        XCTAssertEqual(plan.historyCount, 6)
        XCTAssertEqual(plan.preferences.count, 3)
        XCTAssertEqual(plan.summary(existing: existing),
                       "Replaces your 2 reminders and 1 habit and their history with 2 reminders, 2 habits and 6 history entries.")
    }

    func testMergeAddsOnlyWhatIsMissing() {
        let source = archive()
        let existing = ExistingKeys(reminderIDs: [water], habitIDs: [walk],
                                    logKeys: [source.logs[0].key],
                                    entryKeys: [source.habitEntries[0].key(calendar: calendar)])
        let plan = RestorePlan.make(archive: source, existing: existing, options: RestoreOptions(), calendar: calendar)
        XCTAssertFalse(plan.erasesExisting)
        XCTAssertEqual(plan.reminders.map(\.title), ["Stretch"])
        XCTAssertEqual(plan.habits.map(\.name), ["Read"])
        XCTAssertEqual(plan.logs.count, 2)
        XCTAssertEqual(plan.entries.count, 2)
        XCTAssertEqual(plan.keptReminders, 1)
        XCTAssertEqual(plan.keptHabits, 1)
        XCTAssertEqual(plan.keptHistory, 2)
        XCTAssertTrue(plan.preferences.isEmpty, "Settings are off by default")
        XCTAssertEqual(plan.summary(existing: existing),
                       "Adds 1 reminder, 1 habit and 4 history entries. 2 items are already here and won't change.")
    }

    func testMergeOfSameBackupAddsNothing() {
        let source = archive()
        let existing = ExistingKeys(reminderIDs: Set(source.reminders.map(\.uuid)), habitIDs: Set(source.habits.map(\.uuid)),
                                    logKeys: Set(source.logs.map(\.key)),
                                    entryKeys: Set(source.habitEntries.map { $0.key(calendar: calendar) }))
        let plan = RestorePlan.make(archive: source, existing: existing, options: RestoreOptions(), calendar: calendar)
        XCTAssertTrue(plan.isEmpty)
        XCTAssertEqual(plan.summary(existing: existing), "Nothing to add: this Mac already has everything in the backup.")
    }

    func testWithoutHistoryDuplicatesAndOrphans() {
        var source = archive()
        source.reminders.append(source.reminders[0])
        source.habitEntries.append(HabitEntryRecord(habitUUID: UUID(), day: at(20), count: 2))
        source.habitEntries.append(HabitEntryRecord(habitUUID: walk, day: at(20, 15), count: 1))
        let full = RestorePlan.make(archive: source, existing: ExistingKeys(), options: RestoreOptions(), calendar: calendar)
        XCTAssertEqual(full.reminders.count, 2, "A reminder listed twice is restored once")
        XCTAssertEqual(full.entries.count, 3, "Orphaned and same-day duplicate check-ins are dropped")

        let noHistory = RestorePlan.make(archive: source, existing: ExistingKeys(),
                                         options: RestoreOptions(mode: .merge, includeHistory: false, includeSettings: false),
                                         calendar: calendar)
        XCTAssertEqual(noHistory.historyCount, 0)
        XCTAssertEqual(noHistory.summary(existing: ExistingKeys()), "Adds 2 reminders and 2 habits.")
    }

    // MARK: CSV

    func testReminderCSV() {
        let csv = HistoryCSV.reminders(archive().logs, from: at(20), through: at(21, 23, 59), calendar: calendar)
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}Date,Time,Reminder,Category,Status,Snoozed Until,Logged At\n"))
        let lines = csv.dropFirst().split(separator: "\n")
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(lines[1], "2026-12-20,09:00,Drink water,Hydration,Done,,2026-12-20 09:02")
        XCTAssertEqual(lines[2], "2026-12-20,10:00,Stretch,Physical Health,Skipped,,2026-12-20 10:02")
        XCTAssertEqual(lines[3], "2026-12-21,09:00,Drink water,Hydration,Snoozed,,2026-12-21 09:02")

        let lastDay = HistoryCSV.reminders(archive().logs, from: at(21), through: at(21, 23, 59), calendar: calendar)
        XCTAssertEqual(lastDay.split(separator: "\n").count, 2)
    }

    func testHabitCSV() {
        let source = archive()
        let csv = HistoryCSV.habits(source.habitEntries, habits: source.habits, from: nil, through: at(22), calendar: calendar)
        let lines = csv.dropFirst().split(separator: "\n")
        XCTAssertEqual(lines.map(String.init), ["Date,Habit,Count,Target,Unit,Goal Met",
                                                "2026-12-20,Read,12,20,pages,No",
                                                "2026-12-20,Walk,1,1,,Yes",
                                                "2026-12-21,Read,20,20,pages,Yes"])
    }

    func testCSVEscaping() {
        XCTAssertEqual(HistoryCSV.escape("plain"), "plain")
        XCTAssertEqual(HistoryCSV.escape("Water, then tea"), "\"Water, then tea\"")
        XCTAssertEqual(HistoryCSV.escape("Say \"hi\""), "\"Say \"\"hi\"\"\"")
        XCTAssertEqual(HistoryCSV.escape("two\nlines"), "\"two\nlines\"")
        XCTAssertEqual(HistoryCSV.escape("=SUM(A1)"), "'=SUM(A1)")
        XCTAssertEqual(HistoryCSV.escape("-5 push-ups"), "'-5 push-ups")
        XCTAssertEqual(HistoryCSV.escape("Café ☕️"), "Café ☕️")
    }

    func testExportRanges() {
        let now = at(21, 15)
        XCTAssertEqual(ExportRange.week.start(endingAt: now, calendar: calendar), at(15))
        XCTAssertEqual(ExportRange.month.start(endingAt: now, calendar: calendar), TestCalendar.date(2026, 11, 22))
        XCTAssertNil(ExportRange.all.start(endingAt: now, calendar: calendar))
    }

    // MARK: Automatic backups

    func testAutomaticBackupNamesAndPruning() {
        XCTAssertEqual(AutoBackup.dailyFileName(for: at(21, 9), calendar: calendar), "Dayglim 2026-12-21.dayglimbackup")
        XCTAssertEqual(AutoBackup.safetyFileName(for: at(21, 9, 5), calendar: calendar), "Dayglim before restore 2026-12-21 0905.dayglimbackup")
        XCTAssertEqual(AutoBackup.day(ofDailyFile: "Dayglim 2026-12-21.dayglimbackup", calendar: calendar), at(21))
        XCTAssertNil(AutoBackup.day(ofDailyFile: "Dayglim before restore 2026-12-21 0905.dayglimbackup", calendar: calendar))
        XCTAssertNil(AutoBackup.day(ofDailyFile: "notes.txt", calendar: calendar))

        let names = (10...21).map { AutoBackup.dailyFileName(for: at($0), calendar: calendar) }
            + (1...5).map { AutoBackup.safetyFileName(for: at(20, $0), calendar: calendar) } + ["notes.txt"]
        let deleted = AutoBackup.filesToDelete(names, calendar: calendar)
        XCTAssertEqual(Set(deleted), Set((10...14).map { AutoBackup.dailyFileName(for: at($0), calendar: calendar) }
            + (1...2).map { AutoBackup.safetyFileName(for: at(20, $0), calendar: calendar) }))
        XCTAssertFalse(deleted.contains("notes.txt"))

        XCTAssertFalse(AutoBackup.isDue(existing: names, now: at(21, 18), calendar: calendar))
        XCTAssertTrue(AutoBackup.isDue(existing: names, now: at(22, 8), calendar: calendar))
        XCTAssertTrue(AutoBackup.isDue(existing: [], now: at(22, 8), calendar: calendar))
    }

    func testBackupsFromWhenTheAppWasCalledDailyOS() {
        let daily = (10...16).map { "DailyOS 2026-12-\($0).dailyosbackup" }, safety = "DailyOS before restore 2026-12-16 0905.dailyosbackup"
        XCTAssertEqual(AutoBackup.day(ofDailyFile: daily[6], calendar: calendar), at(16))
        XCTAssertNil(AutoBackup.day(ofDailyFile: safety, calendar: calendar))
        XCTAssertTrue(AutoBackup.isSafetyFile(safety))
        XCTAssertFalse(AutoBackup.isDue(existing: daily, now: at(16, 9), calendar: calendar))
        // They make room for new ones, oldest first.
        let names = daily + [safety] + [17, 18].map { AutoBackup.dailyFileName(for: at($0), calendar: calendar) }
        XCTAssertEqual(Set(AutoBackup.filesToDelete(names, calendar: calendar)), Set(daily.prefix(2)))
    }
}
