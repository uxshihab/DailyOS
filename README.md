# DailyOS

A native macOS daily wellness assistant: scheduled reminders, real system notifications with
actions, in-app animated alerts, habit tracking and insights. Built with Swift, SwiftUI,
SwiftData, Swift Charts and native macOS APIs. No web views.

**Status:** Phase 1 (foundation and UI).

## Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later (the project uses folder-synchronized groups, project format 77)

## Run

1. Open `DailyOS.xcodeproj` in Xcode.
2. Select the **DailyOS** scheme and **My Mac**.
3. Press **⌘R**.

The project signs with *Sign to Run Locally*, so no Apple developer team is needed. To use
**Launch at login** reliably, or to distribute the app, set your team under
*Signing & Capabilities*.

On first launch DailyOS is empty. Choose **Add Recommended Reminders** on Today, or start from
a category's templates. In Debug builds, **Settings → Data → Sample data** loads four weeks of
example history for exploring Habits, Schedule and Insights.

Command line:

```bash
xcodebuild -project DailyOS.xcodeproj -scheme DailyOS -destination 'platform=macOS' build
```

```bash
xcodebuild -project DailyOS.xcodeproj -scheme DailyOS -destination 'platform=macOS' test
```

## Features

| Area | What works |
| --- | --- |
| **Today** | Greeting and date, daily completion ring, completed / remaining / skipped totals, a timeline with a live "now" marker, category filters, an Up Next list, today's habits, and quick done / skip / snooze / undo |
| **Reminders** | Create, edit, duplicate, enable/disable and delete. Repeat options: once, daily, weekdays, weekends, specific days, or every N minutes within a time window. Per-reminder snooze, sound and alert animation. Inline validation |
| **Categories** | Eight categories (Hydration, Eye Care, Physical Health, Food & Nutrition, Sleep & Rest, Personal Care, Work & Productivity, Mental Wellness), each with an SF Symbol, colour, description and templates |
| **Habits** | Daily goals with counts (for example 8 glasses), chosen days, current and best streaks, a weekly progress strip, tappable week days, archive and restore |
| **Schedule** | Day (hour by hour), Week (repeating reminders grouped per day) and Month (category dots and completion) views, with previous / today / next navigation |
| **Insights** | Daily completion bars, completed vs skipped vs missed donut, category performance, 8-week consistency line, habit streaks (Swift Charts) |
| **Settings** | General (name, launch at login), Appearance (system / light / dark), Notifications (permission, test notification), Sound (default, preview, volume), Animation (style, live preview), reminder defaults, quiet hours, data management |
| **Notifications** | Real `UNUserNotificationCenter` scheduling with **Mark as Done** and **Snooze** actions. While DailyOS is frontmost, an animated in-app alert replaces the banner |

Keyboard: **⌘N** new reminder, **⇧⌘N** new habit, **⌘1–⌘5** sections, **⌘0** all reminders,
**⌘,** settings.

## How notifications are scheduled

macOS keeps a limited number of pending notifications per app, so DailyOS plans a **rolling
window**: the soonest 60 occurrences over the next 7 days, skipping quiet hours and anything
already done, skipped or snoozed (`Services/NotificationPlanner.swift`). It re-plans on
launch, when a reminder changes, when a new day starts, on wake and when the app becomes
active. Turn on **Launch at login** so the window keeps rolling forward.

Reminder sounds use the built-in macOS alert sounds. They are copied into the app's sandboxed
`Library/Sounds` folder so notifications can play them. If a copy fails, the system default
sound is used.

## Project structure

```
DailyOS/
├── App/          App entry, AppModel (state + actions), root split view, sidebar, menu commands
├── Core/         Design system (spacing, type, colours, card/hover styles), persistence, sidebar items
├── Models/       SwiftData models (Reminder, ReminderLog, Habit, HabitEntry) and value types
│                 (ReminderSchedule, ReminderDraft, HabitDraft, categories, templates, preferences)
├── Services/     RecurrenceEngine, NotificationPlanner, InsightsCalculator, HabitProgress,
│                 NotificationService, SoundService, LaunchAtLoginService, stores, sample data
├── Features/     Today, Reminders, Habits, Schedule, Insights, Settings, Alerts
├── Components/   Reusable views: SymbolTile, CategoryIcon/Badge, ProgressRing, StatTile,
│                 SectionHeader/PageHeader, WeekdayPicker, FilterChip, empty states
├── Resources/    Asset catalog (app icon, accent colour)
└── Utilities/    Date and formatting helpers
DailyOSTests/     XCTest suites for scheduling, validation, streaks, planning and insights
Config/           Entitlements (App Sandbox)
```

**Architecture.** Views are declarative and send user actions to `AppModel`. `AppModel` calls
the stores (`ReminderStore`, `HabitStore`) for persistence and `NotificationService` for
scheduling. Scheduling, validation, streak and analytics rules are plain Swift value types
(Foundation only) in `Models/` and `Services/`, so they can be unit tested without UI.
Editors work on drafts (`ReminderDraft`, `HabitDraft`) and only write to SwiftData on Save.
History (`ReminderLog`) is kept when a reminder is deleted, so Insights stay accurate.

## Manual test checklist

- [ ] Navigation: every sidebar item, ⌘1–⌘5, ⌘0, and Settings (⌘,) open the right screen
- [ ] Create a reminder with each repeat type, edit it, disable it and delete it
- [ ] Validation: empty title, no days selected, an end time before the start time, a one-time date in the past
- [ ] Complete, skip, snooze and undo from Today, Schedule (Day) and the context menus
- [ ] Settings → Notifications → **Send Test Notification**, then use **Mark as Done** / **Snooze** on a real reminder notification
- [ ] Settings → Animation → **Preview** each style; check that Reduce Motion is respected
- [ ] Light, dark and system appearance
- [ ] Resize the window from the minimum size (920×620) to full screen; Today and Insights switch between one and two columns
