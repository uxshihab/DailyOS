import SwiftData
import XCTest
@testable import DailyOS

/// How reminders were stored up to DailyOS 1.2, before they could wait for an answer.
private enum Before {
    @Model
    final class Reminder {
        var uuid: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        var categoryRaw: String = "hydration"
        var repeatRaw: String = "daily"
        var startDate: Date = Date()
        var hour: Int = 9
        var minute: Int = 0
        var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
        var intervalMinutes: Int = 60
        var windowStartMinutes: Int = 540
        var windowEndMinutes: Int = 1080
        var isEnabled: Bool = true
        var snoozeMinutes: Int = 10
        var soundRaw: String = "glass"
        var animationRaw: String = "gentle"
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        @Relationship(deleteRule: .nullify, inverse: \Before.ReminderLog.reminder)
        var logs: [Before.ReminderLog]? = []

        init(title: String, minute: Int) {
            self.title = title
            self.minute = minute
        }
    }

    @Model
    final class ReminderLog {
        var uuid: UUID = UUID()
        var reminderUUID: UUID = UUID()
        var title: String = ""
        var categoryRaw: String = "hydration"
        var occurrenceDate: Date = Date()
        var statusRaw: String = "completed"
        var loggedAt: Date = Date()
        var snoozedUntil: Date?
        var reminder: Before.Reminder?

        init(_ reminder: Before.Reminder) {
            self.reminderUUID = reminder.uuid
            self.title = reminder.title
            self.reminder = reminder
        }
    }
}

final class StoreTests: XCTestCase {
    @MainActor
    func testDataFromAnOlderVersionIsStillThere() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("DailyOS.store")

        try autoreleasepool {
            let schema = Schema([Before.Reminder.self, Before.ReminderLog.self, Habit.self, HabitEntry.self])
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: file)])
            let medicine = Before.Reminder(title: "Medicine", minute: 45)
            container.mainContext.insert(medicine)
            container.mainContext.insert(Before.ReminderLog(medicine))
            try container.mainContext.save()
        }

        let container = try ModelContainer(for: Persistence.schema, configurations: [ModelConfiguration(schema: Persistence.schema, url: file)])
        let reminder = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<Reminder>()).first)
        XCTAssertEqual(reminder.title, "Medicine")
        XCTAssertEqual(reminder.minute, 45)
        XCTAssertFalse(reminder.waitsForAnswer)
        XCTAssertEqual(reminder.logs?.count, 1)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<ReminderLog>()).first?.reminder?.uuid, reminder.uuid)
        reminder.waitsForAnswer = true
        try container.mainContext.save()
    }
}
