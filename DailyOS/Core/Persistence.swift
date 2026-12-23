import Foundation
import SwiftData
import OSLog

enum Persistence {
    static let schema = Schema([Reminder.self, ReminderLog.self, Habit.self, HabitEntry.self])
    private static let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "Persistence")

    /// Creates the app's store. If the on-disk store can't be opened, falls back to memory and
    /// reports the failure so the UI can warn the user instead of silently losing data.
    @MainActor
    static func makeContainer(inMemory: Bool = false) -> (container: ModelContainer, error: String?) {
        let configuration = ModelConfiguration("DailyOS", schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return (try ModelContainer(for: schema, configurations: [configuration]), nil)
        } catch {
            logger.error("Failed to open store: \(error.localizedDescription, privacy: .public)")
            let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            // An in-memory store with a valid schema cannot fail to open.
            let container = try! ModelContainer(for: schema, configurations: [fallback])
            return (container, String(localized: "DailyOS couldn't open its data store, so changes won't be saved this session. (\(error.localizedDescription))"))
        }
    }
}
