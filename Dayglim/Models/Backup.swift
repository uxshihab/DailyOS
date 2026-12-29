import Foundation

// Backups, restore and history export. Everything here is plain Foundation so the file
// format, merge rules and CSV output can be unit tested; `BackupService` maps it to and
// from SwiftData.

/// One Dayglim backup file (`.dayglimbackup`): readable JSON with every reminder, habit and
/// history entry, plus settings.
struct BackupArchive: Codable, Equatable {
    /// What the file says it is. Unchanged since the app was called DailyOS, so every version reads it.
    static let formatName = "DailyOS Backup"
    static let currentVersion = 1
    static let fileExtension = "dayglimbackup"

    var format = BackupArchive.formatName
    var version = BackupArchive.currentVersion
    var created: Date
    var appVersion: String
    var reminders: [ReminderRecord]
    var logs: [LogRecord]
    var habits: [HabitRecord]
    var habitEntries: [HabitEntryRecord]
    var preferences: [String: PreferenceValue]

    var isEmpty: Bool { reminders.isEmpty && habits.isEmpty && logs.isEmpty && habitEntries.isEmpty }

    // MARK: Encoding

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Reads a backup, telling apart "not a backup", "from a newer Dayglim" and "damaged".
    static func decode(_ data: Data) throws -> BackupArchive {
        struct Header: Decodable {
            var format: String?
            var version: Int?
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(Header.self, from: data), header.format == formatName else {
            throw BackupError.notABackup
        }
        guard let version = header.version, version >= 1 else { throw BackupError.damaged }
        guard version <= currentVersion else { throw BackupError.newerVersion(version) }
        do {
            return try decoder.decode(BackupArchive.self, from: data)
        } catch {
            throw BackupError.damaged
        }
    }

    // MARK: Summary

    /// Earliest and latest history dates (reminder logs and habit check-ins).
    var historyRange: ClosedRange<Date>? {
        let dates = logs.map(\.occurrence) + habitEntries.map(\.day)
        guard let first = dates.min(), let last = dates.max() else { return nil }
        return first...last
    }

    var historyCount: Int { logs.count + habitEntries.count }
}

enum BackupError: Error, Equatable, LocalizedError {
    case notABackup
    case newerVersion(Int)
    case damaged

    var errorDescription: String? {
        switch self {
        case .notABackup: String(localized: "This file isn't a Dayglim backup.")
        case .newerVersion: String(localized: "This backup was made by a newer version of Dayglim.")
        case .damaged: String(localized: "This backup is damaged and can't be read.")
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notABackup: String(localized: "Choose a file ending in .\(BackupArchive.fileExtension), made with Back Up Now or by automatic backups.")
        case .newerVersion: String(localized: "Update Dayglim, then try again.")
        case .damaged: String(localized: "Try another backup, such as one of the automatic daily backups.")
        }
    }
}

// MARK: Records

struct ReminderRecord: Codable, Equatable {
    var uuid: UUID
    var title: String
    var notes: String
    var category: String
    var repeatKind: String
    var startDate: Date
    var hour: Int
    var minute: Int
    var weekdays: [Int]
    var intervalMinutes: Int
    var windowStartMinutes: Int
    var windowEndMinutes: Int
    var isEnabled: Bool
    var snoozeMinutes: Int
    var sound: String
    var animation: String
    var createdAt: Date
    var updatedAt: Date
    /// Not in backups made before Dayglim 1.3.
    var waitsForAnswer: Bool?
}

struct LogRecord: Codable, Equatable {
    var uuid: UUID
    var reminderUUID: UUID
    var title: String
    var category: String
    var occurrence: Date
    var status: String
    var loggedAt: Date
    var snoozedUntil: Date?

    var key: String { OccurrenceKey.make(reminderUUID, occurrence) }
}

struct HabitRecord: Codable, Equatable {
    var uuid: UUID
    var name: String
    var symbolName: String
    var color: String
    var targetCount: Int
    var unit: String
    var weekdays: [Int]
    var createdAt: Date
    var sortOrder: Int
    var isArchived: Bool
}

struct HabitEntryRecord: Codable, Equatable {
    var habitUUID: UUID
    var day: Date
    var count: Int

    func key(calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return "\(habitUUID.uuidString)|\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}

/// A setting value in a backup. Only the types Dayglim's settings use.
enum PreferenceValue: Codable, Equatable {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        }
    }
}

// MARK: Restore

enum RestoreMode: String, CaseIterable, Identifiable {
    /// Adds what the backup has and this Mac doesn't; never changes or removes anything.
    case merge
    /// Erases everything first, then restores the backup exactly.
    case replace

    var id: String { rawValue }
}

struct RestoreOptions: Equatable {
    var mode = RestoreMode.merge
    var includeHistory = true
    var includeSettings = false
}

/// What's already on this Mac, by identity, for merging.
struct ExistingKeys: Equatable {
    var reminderIDs: Set<UUID> = []
    var habitIDs: Set<UUID> = []
    var logKeys: Set<String> = []
    var entryKeys: Set<String> = []
    var reminderCount: Int { reminderIDs.count }
    var habitCount: Int { habitIDs.count }
}

/// Exactly what a restore will write.
struct RestorePlan: Equatable {
    var erasesExisting = false
    var reminders: [ReminderRecord] = []
    var habits: [HabitRecord] = []
    var logs: [LogRecord] = []
    var entries: [HabitEntryRecord] = []
    /// Items left alone because this Mac already has them (merge only).
    var keptReminders = 0
    var keptHabits = 0
    var keptHistory = 0
    var preferences: [String: PreferenceValue] = [:]

    var historyCount: Int { logs.count + entries.count }
    var isEmpty: Bool { reminders.isEmpty && habits.isEmpty && logs.isEmpty && entries.isEmpty && preferences.isEmpty }

    static func make(archive: BackupArchive, existing: ExistingKeys, options: RestoreOptions,
                     calendar: Calendar = .current) -> RestorePlan {
        var plan = RestorePlan()
        plan.erasesExisting = options.mode == .replace
        let current = options.mode == .replace ? ExistingKeys() : existing

        var seenReminders = current.reminderIDs
        for record in archive.reminders {
            if seenReminders.insert(record.uuid).inserted {
                plan.reminders.append(record)
            } else if current.reminderIDs.contains(record.uuid) {
                plan.keptReminders += 1
            }
        }
        var seenHabits = current.habitIDs
        for record in archive.habits {
            if seenHabits.insert(record.uuid).inserted {
                plan.habits.append(record)
            } else if current.habitIDs.contains(record.uuid) {
                plan.keptHabits += 1
            }
        }

        if options.includeHistory {
            var seenLogs = current.logKeys
            for record in archive.logs {
                if seenLogs.insert(record.key).inserted {
                    plan.logs.append(record)
                } else if current.logKeys.contains(record.key) {
                    plan.keptHistory += 1
                }
            }
            // A check-in needs its habit, from the backup or already on this Mac.
            var seenEntries = current.entryKeys
            for record in archive.habitEntries where record.count > 0 && seenHabits.contains(record.habitUUID) {
                let key = record.key(calendar: calendar)
                if seenEntries.insert(key).inserted {
                    plan.entries.append(record)
                } else if current.entryKeys.contains(key) {
                    plan.keptHistory += 1
                }
            }
        }

        if options.includeSettings { plan.preferences = archive.preferences }
        return plan
    }

    /// One sentence for the restore sheet.
    func summary(existing: ExistingKeys) -> String {
        func reminderCount(_ n: Int) -> String { n == 1 ? String(localized: "1 reminder") : String(localized: "\(n) reminders") }
        func habitCount(_ n: Int) -> String { n == 1 ? String(localized: "1 habit") : String(localized: "\(n) habits") }
        var parts: [String] = []
        if !reminders.isEmpty { parts.append(reminderCount(reminders.count)) }
        if !habits.isEmpty { parts.append(habitCount(habits.count)) }
        if historyCount > 0 { parts.append(historyCount == 1 ? String(localized: "1 history entry") : String(localized: "\(historyCount) history entries")) }
        let list = Self.join(parts)

        if erasesExisting {
            let current = Self.join([existing.reminderCount > 0 ? reminderCount(existing.reminderCount) : nil,
                                     existing.habitCount > 0 ? habitCount(existing.habitCount) : nil].compactMap { $0 })
            let restored = list.isEmpty ? String(localized: "nothing") : list
            return current.isEmpty ? String(localized: "Restores \(restored).") : String(localized: "Replaces your \(current) and their history with \(restored).")
        }
        if list.isEmpty && !preferences.isEmpty { return String(localized: "Restores settings only: this Mac already has everything else in the backup.") }
        var text = list.isEmpty ? String(localized: "Nothing to add: this Mac already has everything in the backup.") : String(localized: "Adds \(list).")
        let kept = keptReminders + keptHabits
        if kept > 0, !list.isEmpty {
            text += " " + (kept == 1 ? String(localized: "1 item is already here and won't change.") : String(localized: "\(kept) items are already here and won't change."))
        }
        if !preferences.isEmpty { text += " " + String(localized: "Settings are restored too.") }
        return text
    }

    private static func join(_ parts: [String]) -> String {
        switch parts.count {
        case 0: ""
        case 1: parts[0]
        default: String(localized: "\(parts.dropLast().joined(separator: ", ")) and \(parts[parts.count - 1])")
        }
    }
}

// MARK: History export

enum ExportRange: String, CaseIterable, Identifiable {
    case week, month, quarter, year, all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: String(localized: "Last 7 days")
        case .month: String(localized: "Last 30 days")
        case .quarter: String(localized: "Last 90 days")
        case .year: String(localized: "Last 12 months")
        case .all: String(localized: "All time")
        }
    }

    /// Start of the range (inclusive), or `nil` for all time.
    func start(endingAt now: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .week: return calendar.date(byAdding: .day, value: -6, to: today)
        case .month: return calendar.date(byAdding: .day, value: -29, to: today)
        case .quarter: return calendar.date(byAdding: .day, value: -89, to: today)
        case .year: return calendar.date(byAdding: .year, value: -1, to: today)
        case .all: return nil
        }
    }
}

/// Spreadsheet-friendly CSV: UTF-8 with a byte-order mark (so Excel reads accents and
/// emoji), ISO dates and 24-hour times, and fields quoted as RFC 4180 describes.
enum HistoryCSV {
    static func reminders(_ logs: [LogRecord], from start: Date?, through end: Date,
                          calendar: Calendar = .current) -> String {
        let selected = logs.filter { log in
            log.occurrence <= end && (start == nil || start! <= log.occurrence)
        }
        let sorted = selected.sorted { lhs, rhs in
            lhs.occurrence == rhs.occurrence ? lhs.title < rhs.title : lhs.occurrence < rhs.occurrence
        }
        let rows: [[String]] = sorted.map { reminderRow($0, calendar) }
        return document(header: ["Date", "Time", "Reminder", "Category", "Status", "Snoozed Until", "Logged At"], rows: rows)
    }

    private static func reminderRow(_ log: LogRecord, _ calendar: Calendar) -> [String] {
        let category: String = ReminderCategory(rawValue: log.category)?.exportName ?? log.category
        var snoozed = ""
        if let until = log.snoozedUntil { snoozed = date(until, calendar) + " " + time(until, calendar) }
        let logged: String = date(log.loggedAt, calendar) + " " + time(log.loggedAt, calendar)
        return [date(log.occurrence, calendar), time(log.occurrence, calendar), log.title, category,
                statusTitle(log.status), snoozed, logged]
    }

    static func habits(_ entries: [HabitEntryRecord], habits: [HabitRecord], from start: Date?, through end: Date,
                       calendar: Calendar = .current) -> String {
        let byID = Dictionary(habits.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let selected = entries.filter { entry in
            entry.count > 0 && entry.day <= end && (start == nil || start! <= entry.day) && byID[entry.habitUUID] != nil
        }
        let sorted = selected.sorted { lhs, rhs in
            let left = byID[lhs.habitUUID]?.name ?? "", right = byID[rhs.habitUUID]?.name ?? ""
            return lhs.day == rhs.day ? left < right : lhs.day < rhs.day
        }
        var rows: [[String]] = []
        for entry in sorted {
            guard let habit = byID[entry.habitUUID] else { continue }
            rows.append(habitRow(entry, habit, calendar))
        }
        return document(header: ["Date", "Habit", "Count", "Target", "Unit", "Goal Met"], rows: rows)
    }

    private static func habitRow(_ entry: HabitEntryRecord, _ habit: HabitRecord, _ calendar: Calendar) -> [String] {
        let goal = max(habit.targetCount, 1)
        let met = entry.count >= goal ? "Yes" : "No"
        return [date(entry.day, calendar), habit.name, String(entry.count), String(goal), habit.unit, met]
    }

    static func document(header: [String], rows: [[String]]) -> String {
        "\u{FEFF}" + ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    /// Quotes fields with commas, quotes or line breaks, and defuses text a spreadsheet
    /// would run as a formula (a reminder named "=1+1", say).
    static func escape(_ field: String) -> String {
        var value = field
        if let first = value.first, "=+-@\t\r".contains(first) { value = "'" + value }
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func statusTitle(_ raw: String) -> String {
        switch LogStatus(rawValue: raw) {
        case .completed: "Done"
        case .skipped: "Skipped"
        case .snoozed: "Snoozed"
        case nil: raw
        }
    }

    static func date(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func time(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}

// MARK: Automatic backups

/// Daily backups kept in Dayglim's own folder: one per day, the newest seven kept, plus the
/// newest three safety copies taken just before a restore replaces everything.
enum AutoBackup {
    static let keepDaily = 7
    static let keepSafety = 3
    /// Backups made before 1.3.0 have the app's old name. They're listed, and cleared away, like the rest.
    private static let names = [(app: "Dayglim", ending: BackupArchive.fileExtension), (app: "DailyOS", ending: "dailyosbackup")]
    private static let safety = " before restore "

    static func dailyFileName(for date: Date, calendar: Calendar = .current) -> String {
        "\(names[0].app) \(HistoryCSV.date(date, calendar)).\(names[0].ending)"
    }

    static func safetyFileName(for date: Date, calendar: Calendar = .current) -> String {
        let time = HistoryCSV.time(date, calendar).replacingOccurrences(of: ":", with: "")
        return "\(names[0].app)\(safety)\(HistoryCSV.date(date, calendar)) \(time).\(names[0].ending)"
    }

    /// The day a daily backup was made, from its file name.
    static func day(ofDailyFile name: String, calendar: Calendar = .current) -> Date? {
        guard !isSafetyFile(name), let known = names.first(where: { name.hasPrefix($0.app + " ") && name.hasSuffix("." + $0.ending) }) else { return nil }
        let stamp = name.dropFirst(known.app.count + 1).dropLast(known.ending.count + 1)
        let parts = stamp.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func isSafetyFile(_ name: String) -> Bool {
        names.contains { name.hasPrefix($0.app + safety) && name.hasSuffix("." + $0.ending) }
    }

    /// A backup is due when there's none from today yet.
    static func isDue(existing names: [String], now: Date, calendar: Calendar = .current) -> Bool {
        !names.contains { name in day(ofDailyFile: name, calendar: calendar).map { calendar.isDate($0, inSameDayAs: now) } ?? false }
    }

    /// Files to delete so only the newest daily and safety backups remain. Other files are
    /// never touched.
    static func filesToDelete(_ names: [String], calendar: Calendar = .current) -> [String] {
        let daily = names.compactMap { name in day(ofDailyFile: name, calendar: calendar).map { (name, $0) } }
            .sorted { $0.1 > $1.1 }
        // By name, so by day, and the old name comes last.
        let copies = names.filter(isSafetyFile).sorted(by: >)
        return daily.dropFirst(keepDaily).map(\.0) + copies.dropFirst(keepSafety)
    }
}
