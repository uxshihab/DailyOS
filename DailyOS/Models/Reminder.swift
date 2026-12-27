import Foundation
import SwiftData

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
    /// Its card stays on screen until it's answered, for what mustn't be missed.
    var waitsForAnswer: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    /// History is kept when a reminder is deleted so the report stays accurate.
    @Relationship(deleteRule: .nullify, inverse: \ReminderLog.reminder)
    var logs: [ReminderLog]? = []

    init(draft: ReminderDraft) {
        self.uuid = UUID()
        self.createdAt = Date()
        self.title = draft.trimmedTitle
        self.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        self.categoryRaw = draft.category.rawValue
        self.repeatRaw = draft.schedule.kind.rawValue
        self.startDate = draft.schedule.startDate
        self.hour = draft.schedule.hour
        self.minute = draft.schedule.minute
        self.weekdays = draft.schedule.customWeekdays.sorted()
        self.intervalMinutes = draft.schedule.intervalMinutes
        self.windowStartMinutes = draft.schedule.windowStartMinutes
        self.windowEndMinutes = draft.schedule.windowEndMinutes
        self.isEnabled = draft.isEnabled
        self.snoozeMinutes = draft.snoozeMinutes
        self.soundRaw = draft.sound.rawValue
        self.animationRaw = draft.alertAnimation.rawValue
        self.waitsForAnswer = draft.waitsForAnswer
        self.updatedAt = Date()
    }

    func apply(_ draft: ReminderDraft) {
        title = draft.trimmedTitle
        notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        category = draft.category
        schedule = draft.schedule
        isEnabled = draft.isEnabled
        snoozeMinutes = draft.snoozeMinutes
        sound = draft.sound
        animation = draft.alertAnimation
        waitsForAnswer = draft.waitsForAnswer
        updatedAt = Date()
    }

    var category: ReminderCategory {
        get { ReminderCategory(rawValue: categoryRaw) ?? .hydration }
        set { categoryRaw = newValue.rawValue }
    }

    var sound: ReminderSound {
        get { ReminderSound(rawValue: soundRaw) ?? .system }
        set { soundRaw = newValue.rawValue }
    }

    var animation: AlertAnimation {
        get { AlertAnimation(rawValue: animationRaw) ?? .gentle }
        set { animationRaw = newValue.rawValue }
    }

    var schedule: ReminderSchedule {
        get {
            ReminderSchedule(kind: RepeatKind(rawValue: repeatRaw) ?? .daily,
                             startDate: startDate, hour: hour, minute: minute,
                             customWeekdays: Set(weekdays), intervalMinutes: intervalMinutes,
                             windowStartMinutes: windowStartMinutes, windowEndMinutes: windowEndMinutes)
        }
        set {
            repeatRaw = newValue.kind.rawValue
            startDate = newValue.startDate
            hour = newValue.hour
            minute = newValue.minute
            weekdays = newValue.customWeekdays.sorted()
            intervalMinutes = newValue.intervalMinutes
            windowStartMinutes = newValue.windowStartMinutes
            windowEndMinutes = newValue.windowEndMinutes
        }
    }

    var draft: ReminderDraft {
        var draft = ReminderDraft()
        draft.title = title
        draft.notes = notes
        draft.category = category
        draft.schedule = schedule
        draft.isEnabled = isEnabled
        draft.snoozeMinutes = snoozeMinutes
        draft.sound = sound
        draft.alertAnimation = animation
        draft.waitsForAnswer = waitsForAnswer
        return draft
    }

    var snapshot: ReminderSnapshot {
        ReminderSnapshot(id: uuid, title: title, category: category, schedule: schedule, isEnabled: isEnabled)
    }

    var notificationBody: String {
        notes.isEmpty ? category.nudge : notes
    }
}
