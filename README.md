# Dayglim

A native macOS daily wellness assistant: scheduled reminders that pop up in their own
animated cards, habit tracking and insights. Built with Swift, SwiftUI,
SwiftData, Swift Charts and native macOS APIs. No web views.

**[Download the latest version](https://github.com/uxshihab/Dayglim/releases/latest)**:
`Dayglim.dmg` for macOS 14 or later, on Apple silicon or Intel, or `Dayglim-Setup.exe` for
Windows 10 and 11. See [Download and install](#download-and-install) for the first launch.
Dayglim tells you when a newer version is out.

This page is about the Mac app. The [Windows app](#windows) is its own native app in `Windows/`,
with the same screens, texts and backup files.

## Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later (the project uses folder-synchronized groups, project format 77)

## Run

1. Open `Dayglim.xcodeproj` in Xcode.
2. Select the **Dayglim** scheme and **My Mac**.
3. Press **⌘R**.

The project signs with *Sign to Run Locally*, so no Apple developer team is needed. To use
**widgets**, **Launch at login** reliably, or to distribute the app, set your team under
*Signing & Capabilities* for both the **Dayglim** and **DayglimWidgets** targets. A free
Apple ID added in Xcode → Settings → Accounts is enough for widgets on your own Mac.

On first launch Dayglim is empty. Choose **Add Recommended Reminders** on Today, or start from
a category's templates. In Debug builds, **Settings → Data → Sample data** loads four weeks of
example history for exploring Habits, Schedule and Report.

Command line:

```bash
xcodebuild -project Dayglim.xcodeproj -scheme Dayglim -destination 'platform=macOS' build
```

```bash
xcodebuild -project Dayglim.xcodeproj -scheme Dayglim -destination 'platform=macOS' test
```

## Features

| Area | What works |
| --- | --- |
| **Today** | A moving pixel landscape that follows the day, who comes next, six friends (Water, Eyes, Stretch, Meals, Calm, Sleep, and Other when needed) with their next time and a switch that gives them the day off, a ribbon of the whole day, and what Dayglim notices by itself: time without a break, and breaks taken. Clicking a friend shows their reminders, calls the card up, moves the next one, skips it or adds another |
| **Two ways** | Settings → Reminders. **Just remind me**: a card comes, acts it out and leaves; nothing is counted. **Keep a report**: cards have Done and Later from the start, and there are ticks, streaks, the weekly summary and the Report page. No answer is left blank, never "missed". Off for someone new, on for whoever has been answering |
| **Reminders** | Create, edit, duplicate, switch off and delete, all together or one friend at a time, with when in the day each comes. Repeat options: once, daily, weekdays, weekends, specific days, or every N minutes within a time window. Per-reminder sound, animation, what Later means, and **Wait until I answer** for medicine and the like. Inline validation |
| **Friends** | Seven friends bring the eight kinds of reminder that are stored (Personal Care and Work & Productivity share Other). They're named by what they bring, and drawn in code, dot by dot, the same on the Mac and Windows |
| **Habits** | Daily goals with counts (for example 8 glasses), chosen days, current and best streaks, a weekly progress strip, tappable week days, archive and restore |
| **Schedule** | Day (a list with a line at the present moment), Week (a friend at every hour something is due, with quiet hours in grey) and Month (everyday reminders counted, rarer ones written out) |
| **Report** | For those who keep one: daily completion bars, what was done, skipped or left blank, how much of each kind was done, 8-week consistency line, habit streaks (Swift Charts) |
| **Settings** | General (name, launch at login), Appearance (system / light / dark), Reminders (the two ways, how long a card stays, three card designs, popup or macOS notification, sample), Sound (default, preview, volume), Animation (style, live preview), reminder defaults, quiet hours, data management |
| **Menu bar** | Whoever comes next, in their own colours, with the minutes left ("21m"); with a report, optionally how many are done or left instead. Click for the panel: who comes next and when, a picture for each friend to give them the day off, what's coming up, and quiet for 30 minutes, an hour or the rest of today. With a report it also asks about the last few that came by. Right-click for Open, New Reminder, Settings and Quit |
| **Menu-bar-only mode** | Settings → Menu Bar → **Show Dock icon** off: Dayglim starts in the menu bar with no Dock icon or window and stays out of ⌘-Tab. The main window opens from the panel |
| **Global shortcut** | **⌃⌥D** by default, recordable in Settings. Registered with the Carbon hot key API, which works in the App Sandbox without Accessibility permission. If another app owns the combination, Settings says so |
| **Smart timing** | Holds reminders while you're away, in a full-screen video, call or presentation, or mirroring, then reminds you of each one you missed. Time away counts as a break for eye and stretch reminders. See [Smart timing](#smart-timing) |
| **Widgets** | Only in a build signed with an Apple developer team, so not in the downloads. **Today** (small, medium, large): progress, the reminder to act on with a Done button, what's later, habits. **Habits** (small, medium): click a habit to log it. See [Widgets and Shortcuts](#widgets-and-shortcuts) |
| **Shortcuts and Siri** | What's Next, Complete Next Reminder (optionally one category), Snooze Next Reminder, Pause Reminders, Resume Reminders, Log Habit, Get Today's Progress, Open Dayglim. Each has Siri phrases and returns a value for your own shortcuts |
| **Links** | `dayglim://today`, `habits`, `schedule`, `insights`, `settings` and `new-reminder` open Dayglim at that place, from widgets, Shortcuts or `open` in Terminal |
| **Backup and restore** | One `.dayglimbackup` file with every reminder, habit, history entry and setting. Restore shows what a backup contains, then either adds what's missing or replaces everything (after saving a safety copy). Automatic daily backups keep the last 7 days. See [Backup and export](#backup-and-export) |
| **History export** | Reminder and habit history as CSV for Numbers, Excel or Google Sheets, for the last 7, 30 or 90 days, 12 months or all time |
| **Welcome** | On a first launch with no data: what Dayglim does and your name; then how popups look (**Show Me** pops up a sample), with open at login and the menu bar item; then a starter set of reminders to pick from. Help → Welcome to Dayglim shows it again |
| **Pause** | Quiet for 30 minutes, an hour or until tomorrow: from Today, the menu bar panel, its right-click menu, the Reminders menu, a card's arrow or Shortcuts. While it's quiet it rains on Today, which says until when, with Resume |
| **Quiet hours** | A daily window with no popups (Settings → Quiet Hours). While it lasts, Sleep is in the menu bar, and the panel and Today say until when. Reminders due in it are faded on the day's ribbon and in Schedule, the menu bar doesn't count down to them, and the reminder editor warns when you pick such a time. One you moved there yourself still pops up |
| **Guided breaks** | Eye, stretch and breathing cards have **Start**: a quiet landscape covers the screen with a friend, a countdown and one instruction at a time. **Not Now** or Esc stops it. Lengths are in Settings → Guided Breaks |
| **Weekly summary** | With a report, once a week (Sunday at 6 PM unless you change it) a card sums up the last 7 days: share done, change from the week before, a bar for each day, your best habit streak and what you left blank most. The same card is at the top of Report. If your Mac was off, it shows when you're back, up to 36 hours late |
| **Reminder check** | When reminders can't reach you, Today and the menu bar panel say why and show the one button that fixes it. With Dayglim popups that's only when reminders are turned off. With macOS notifications it also covers permission, blocked notifications and the alert style |
| **About** | Dayglim → About Dayglim: version and build, privacy promises, and shortcuts to the welcome and to Backup & Export |
| **Updates** | When a new version is published, a popup shows what's new and downloads it, with Skip This Version and Remind Me Later. Dayglim → Check for Updates…, or Settings → Updates. See [Publishing an update](#publishing-an-update) |
| **Bangla** | The whole app in Bangla, with Bangla numbers and dates. It follows your Mac's language, or choose it in Settings → General → Language, then **Reopen Now**. Widgets follow the Mac's language. Siri has no Bangla, so its phrases stay English, and spreadsheets keep English column names. Reminders you already added keep the words they were added with |
| **Accessibility** | Every icon-only button has a VoiceOver label. Rows have an "Edit Reminder" action in place of double-click. Month days are buttons the keyboard can reach, read as "Monday, December 21, 2 of 3 done". Chart bars read their date and completion. Alert animations follow Reduce Motion |
| **Reminder popups** | Dayglim's own cards, one for each reminder, each time it's due. A friend jumps up, acts the reminder out, and the card leaves by itself after 5 seconds (3 to 12, in Settings). Point at it and it waits, with **Done**, **Later** and other times or **Skip** behind the arrow. They float in a corner you choose, in three sizes, over any app without taking the keyboard. No permission needed. Settings → Reminders can switch to macOS notifications. |

Keyboard: **⌘N** new reminder, **⇧⌘N** new habit, **⌘1–⌘6** sections, **⌘,** settings, and **⌃⌥D** from any app to open the menu bar panel (changeable in Settings).

## How reminders reach you

**Dayglim popups** (the default) need no permission. `ReminderPopupCenter` waits for each
reminder's time and floats its card in a non-activating `NSPanel`; `PopupQueue` decides what's
due and whose turn it is (Foundation only, unit tested):

- One card shows at a time. When several are due together they come one after the other, each
  with its sound. One that waits for its answer lets the others go first, then comes back. A
  reminder never has two cards: a newer time takes the older one's place.
- A card has one of three designs, chosen in Settings → Reminders: a small scene, all pixel, or
  the friend sitting on top. The pixel font is Jersey 10 (`Resources/Fonts`, SIL Open Font License).
- A card leaves by itself. Its time stands still while you point at it, use its menu, or can't
  see it. A pointer that was already resting there doesn't count. A reminder that waits for its
  answer stays, and so does the weekly summary.
- A reminder can be ticked from its time on, never before (`canAct(at:)`). One that's still ahead
  can only be moved, skipped or brought back.
- Answering anywhere, such as in the menu bar or a widget, closes its card.
- Cards hide during full-screen video, calls and presentations, while mirroring and during a guided break, and come back afterwards.
- While you're typing, a popup waits for a 3-second gap, for up to a minute. Dayglim only asks
  macOS how long ago a key was pressed, never which one, so it needs no permission.
- Dayglim must be running. Closing its window is fine, but nothing pops up after you quit it,
  so the welcome offers to open it at login. Snoozes are restored at the next launch.
- They also appear during a Focus, because Dayglim can't tell which one is on.

**macOS notifications** are the other choice in Settings → Reminders. They need permission, and
arrive even after Dayglim has quit. Only one of the two is ever scheduled, from the same plan.

macOS keeps a limited number of pending notifications per app, so Dayglim plans a **rolling
window**: the soonest 60 occurrences over the next 7 days, skipping quiet hours and anything
already done, skipped or snoozed (`Services/NotificationPlanner.swift`). It re-plans on
launch, when a reminder changes, when a new day starts, on wake and when the app becomes
active. Turn on **Launch at login** so the window keeps rolling forward.

Sounds are the built-in macOS alert sounds; new Water reminders come with Bottle. They are copied into the app's sandboxed
`Library/Sounds` folder so notifications can play them. If a copy fails, the system default
sound is used.

## Menu bar companion

The status item is an `NSStatusItem` with an `NSPopover` hosting SwiftUI
(`Services/MenuBarController.swift`, `Features/MenuBar/MenuBarPanel.swift`), so the global
shortcut can open the panel directly. The icon is the friend
who comes next. The panel follows Dayglim's Theme setting. What the
item shows is computed by `MenuBarStatus` (Foundation only, unit tested) and refreshed when
data changes, each minute, on wake and when the day changes.

## Smart timing

Dayglim holds reminders back when they can't help, and catches up gently afterwards.
Configure it in **Settings → Smart Timing**.

| When | What happens |
|---|---|
| **You're away**: locked, asleep, the screen saver, or no keyboard or mouse input for 5 minutes (2–15, configurable) | Reminders waiting to pop up are withdrawn, and Sleep is in the menu bar |
| **A full-screen video, call or presentation is in front** for more than 20 seconds | Same, so nothing pops up over your slides. Working in an ordinary full-screen window doesn't hold anything: Dayglim tells them apart by whether the display is being kept awake |
| **You're mirroring a display** | Same |
| **You come back** | Reminders are planned again. A minute later, each reminder that came due in the last 3 hours of the hold arrives on its own, once per reminder at its latest time. **When I'm back** can instead send **One summary of what I missed** (no buttons) or **Stay quiet**. Withdrawn snoozes come back |
| **Your time away was a real break** (5 minutes or more, configurable) | It's counted on Today. Eye and stretch reminders that came due while you were away don't come afterwards, and with a report they're logged as done. A repeating one due again within ¾ of its interval also counts |

Today and Settings show how long you've been at your Mac since your last break. After
90 minutes it turns orange in Settings.

**Focus modes:** Dayglim popups appear during a Focus. macOS notifications are silenced by a
Focus that doesn't allow Dayglim. Sandboxed apps can't read which Focus is on without asking
for extra permission, so Dayglim doesn't hold reminders for one.

macOS announces when the screen saver, a lock or sleep starts and ends. If an end goes missing, Dayglim
notices you're back from your input, so reminders are never held for good. **Settings → Reminders** says
what's next ("Next popup: Drink a glass of water, 3:20 PM"), or why nothing is coming.

The rules live in `Models/SmartTiming.swift` (`PresenceTracker`, `AwaySignals`, `CatchUpPlanner`) as plain
Foundation code with unit tests. `Services/PresenceMonitor.swift` samples macOS every 10
seconds and on lock, sleep, screen saver and display events. It uses only public APIs that
need no permission: input idle time, window bounds of the frontmost app (not titles or
contents) and the display mirror set.

## Widgets and Shortcuts

**Widgets** live in a WidgetKit extension (`DayglimWidgets/`). The extension doesn't open the
database. Dayglim writes a small JSON snapshot of today's and tomorrow's reminders and
today's habits to a shared App Group folder whenever something changes, and at midnight and
on wake. It then asks WidgetKit to reload. The widget plans its own updates for each time a
reminder comes due and for midnight, so it stays current even when nothing changes in the app.

Pressing **Done** or a habit in a widget:

1. updates the widget at once,
2. queues the press as a file in the shared folder,
3. pings Dayglim (a Darwin notification), which applies it right away and publishes the real
   state. If Dayglim isn't running, it applies queued presses the next time it starts.

The App Group is `<TeamID>.` followed by the app's bundle identifier. macOS lets an app use a group prefixed with
its own team ID without asking. An ad-hoc signed build (the project default, and CI) has no
team, so widgets can't work there: Settings leaves them out, and CI takes the extension out of
the DMG. They come back on their own in a build signed with a team. Everything else works without.

**Shortcuts and Siri** use App Intents in the app itself (`Dayglim/Intents/`). The actions run
inside Dayglim against your real data; if Dayglim isn't running, macOS starts it. They share
one rule with the widgets: they act on the earliest reminder whose time has come
(`WidgetSnapshot.actionable`), and say what's next when nothing is due yet. Phrases include "What's next in
Dayglim", "Log Hydration in Dayglim", "Log *habit* in Dayglim" and "How am I doing in Dayglim".
**Settings → Siri & Shortcuts** lists them.

## Download and install

1. Download `Dayglim.dmg` from the [latest release](https://github.com/uxshihab/Dayglim/releases/latest),
   open it and drag Dayglim to Applications.
2. This build is signed ad hoc, not notarized, so the first time you open it macOS says it
   can't check it for malicious software. Click **Done**, then go to **System Settings →
   Privacy & Security**, scroll down and click **Open Anyway** next to Dayglim.

On **Windows**, download and open `Dayglim-Setup.exe`. It isn't signed with a paid certificate, so
Windows may say it protected your PC: click **More info**, then **Run anyway**. It installs for
you only, without an administrator, and opens in the tray next to the clock.

Test builds between releases are under **Artifacts** on each run's Actions page, for a week.

To ship a notarized build that opens without that step, and gets working widgets, sign it
with a Developer ID from a paid Apple Developer account and notarize it with
`xcrun notarytool`.

The app has a privacy manifest (`PrivacyInfo.xcprivacy`) that declares no tracking and no
collected data, and gives the reason it reads its own settings (`CA92.1`).
`Localizable.xcstrings` is the string catalog: Xcode fills it with every interface string
when you build in Xcode, and it holds the Bangla translations.

## Publishing an update

Installed copies look for a newer release in this repository, `uxshihab/Dayglim`, and in a
second one for releases only (`DayglimUpdateRepositories` in `Config/Dayglim-Info.plist`), and
offer the highest version that has a disk image. An app can only read **public** repositories,
so one of the two has to be public. There's nothing to set up while this one is.

This repository had another name before 1.4.0, which is on that list too. Don't make a new repository
with the earlier name: GitHub would stop sending the old address here.

**Only if this repository goes private again:** updates then come from the second one
(`UPDATES` in `.github/workflows/build.yml`), which holds just the DMGs and release notes. For CI to publish there, generate a fine-grained
token with access to only that repository (**Contents: Read and write**) and add it here
under **Settings → Secrets and variables → Actions** as `RELEASES_TOKEN`.

**Each release**

1. Edit the "What's new" list in `.github/release-notes.md`.
2. In this repository, open **Releases → Draft a new release**, type a new tag on `main` that's
   higher than the last one, such as `v1.2.0`, and click **Publish release**. The title and
   notes can stay empty: CI fills them in.
3. CI builds that version and attaches `Dayglim.dmg`. From then on installed copies offer it.

Installed copies check when they open, every 6 hours after that, and when the window comes forward. The popup
comes forward without taking the keyboard, and waits while you're away, in a full-screen video, call or
presentation, or mirroring. It shows the notes up to the "Install" heading. **Update Now** installs the new
version and opens it. Data and settings are kept.

Dayglim is sandboxed, so it can't replace itself, and macOS marks what it saves as downloaded. An XPC service
inside it (`DayglimUpdater/`), which isn't sandboxed, does that one job: it downloads the disk image from this
repository's releases, checks it against GitHub's SHA-256 fingerprint, the bundle identifier, the version and the
code signature, and swaps the two apps. When it can't (opened from the disk image, or macOS doesn't allow it),
the disk image is saved to Downloads, to drag onto Applications by hand.

Only a higher version counts, so tag every release above the last. Drafts and pre-releases are
ignored. Copies from before 1.1.0 have no update check and need one manual install. The rules
are in `Models/UpdateCheck.swift` (unit tested); `Services/UpdateService.swift` talks to
GitHub, over HTTPS, and downloads only from that repository's releases.

## Windows

`Windows/` holds the Windows app, written in C# with .NET 10 and [Avalonia](https://avaloniaui.net).
No web views. It does what the Mac app does, except for what belongs to macOS: Siri and Shortcuts,
widgets, macOS notifications, and hiding the Dock icon.

| Folder | What's in it |
| --- | --- |
| `src/Dayglim.Core` | Schedules, planning, popups' rules, smart timing, streaks, insights, backups and update rules. No interface, and the same behaviour as the Swift code. Texts come from the Mac's `DayglimShared/Localizable.xcstrings`; `Texts.windows.json` adds the Bangla for those that mention a PC |
| `src/Dayglim` | The interface. `AppState` runs everything, `Popups` the cards and breaks, `Today`, `Reminders`, `Schedule`, `Pages`, `Insights`, `Editors` and `Settings` the window, `Pictures` the pixel art, `TrayPanel` the panel, and `Platform` everything asked of Windows itself |
| `tests/Dayglim.Tests` | Tests, including that every text has a Bangla translation |
| `installer` | The NSIS installer, and a script that tries it on a real PC |

On Windows, Linux or a Mac with .NET 10:

```bash
dotnet run --project Windows/tests/Dayglim.Tests
```

```bash
dotnet run --project Windows/src/Dayglim -- --shots pictures
```

The second one draws every screen with example data. `Windows/build.sh` makes
`Windows/out/Dayglim-Setup.exe` (it needs NSIS). The **Windows** workflow builds it for each
tagged version, then installs it on a real Windows PC, waits for a popup over another app, clicks
Done, updates over the running copy and uninstalls, before it's attached to the release. The
version is in `Windows/Directory.Build.props` and has to match the tag.

Data is in `%APPDATA%\Dayglim`: one file with the reminders, habits and history, `settings.json` and
automatic backups. A backup made on a Mac can be restored on Windows, and the other way round.

### Microsoft Store

`Windows/store` makes the package for the Microsoft Store, which signs it, so Windows shows no
warning when it's installed from there. The **Microsoft Store** workflow builds `Dayglim.msix` on
Windows, installs it with a test certificate, uses it and removes it. The copy from the Store leaves
updates to the Store, asks Windows itself to open at sign-in, and keeps its data in its own package
folder, where it first copies what the other copy had. `identity.json` has to hold the name and
publisher that Partner Center shows under **Product identity**.

## Backup and export

**Settings → Backup & Export**, or **File → Back Up… / Restore from Backup… / Export History**.

- **Back Up Now** saves one `.dayglimbackup` file (ones from before 1.3.0 open too): readable JSON (`format`, `version`,
  `reminders`, `logs`, `habits`, `habitEntries`, `preferences`). Copy it anywhere, such as
  iCloud Drive, to move Dayglim to another Mac.
- **Restore** reads a backup and shows what it contains (dates, counts, history range) and
  exactly what will change, before anything does:
  - **Add what's missing** (the default) adds reminders, habits and history this Mac doesn't
    have, matched by their IDs. It never changes or removes anything.
  - **Replace all data** first saves the current data as a safety backup ("Dayglim before
    restore …", the newest three are kept), then restores the backup exactly.
  - History and settings can each be left out.
- **Automatic backups**, on by default, write one backup a day (at launch and at midnight)
  to Dayglim's folder in its sandbox container, and keep the newest seven. **Restore** lists
  them by day; **Show in Finder** opens the folder.
- **Export** writes reminder history (date, time, reminder, category, status, snoozed until,
  logged at) or habit history (date, habit, count, target, unit, goal met) as CSV. Files are
  UTF-8 with a byte-order mark so Excel reads accents and emoji. Titles a spreadsheet would
  run as a formula, such as `=1+1`, are prefixed with `'`.

Backups are read defensively. A file that isn't a backup, comes from a newer Dayglim, or is
damaged gets a clear message, and invalid values (an unknown category, hour 25) are clamped
on restore. The format and the merge rules live in `Models/Backup.swift` (Foundation only,
unit tested). `Services/BackupService.swift` maps them to SwiftData. CI backs up the
sample data, restores it into an empty store and checks the result is identical.

## Continuous integration

`.github/workflows/build.yml` runs on a GitHub macOS runner when a `v*` version is tagged, or
when started by hand: **Actions → Build & Test → Run workflow**. It doesn't run on pushes. In a
private repository each minute on a Mac counts as ten of the month's free minutes, so gather
changes and run it once, before a release. Building in Xcode on your own Mac costs nothing.

1. Builds the app, the widget extension and the test bundle, then runs the unit tests.
   **Bundle checks** confirm the widget extension is embedded, the `dayglim` URL scheme is
   registered and the App Intents metadata was generated.
   **Translations** gathers every text Xcode finds in the code and fails if one has no Bangla
   translation, or if its numbers and names don't match (`scripts/check-translations.py`).
2. **Launch checks.** Launches Dayglim normally and in menu-bar-only mode, and checks the Dock
   policy, window, status item and shortcut. It then opens, closes and reopens the main window
   as the panel's button would. Finally it sends itself a `dayglim://habits` link as an Apple
   event, as macOS would, and checks that Habits opens in the existing window. It also backs
   up the sample data, restores it into a fresh store, checks the two match exactly, and
   checks that restoring the same backup again adds nothing.
3. **Snapshots**, only when **screenshots** is ticked. Renders every screen, the reminder editor, the restore sheet, each welcome step, the About
   window and the menu bar panel in light and
   dark mode, plus the minimum window size and every widget size. They are uploaded as the
   `snapshots` artifact. The same run exercises the Shortcuts actions on the demo data and
   prints what Siri would say (`INTENT` lines in the log). A second run renders the screens in Bangla.
4. **Release.** Builds the Release configuration for Apple silicon and Intel, verifies the
   signature, launches it for real and checks it stays up, then packages `Dayglim.dmg`
   (uploaded as an artifact, and published as a GitHub Release for `v*` tags).

The checks use Debug-only launch arguments (`App/SnapshotRunner.swift`): `--demo` (in-memory
sample data, no notification prompts), `--snapshots`, `--launch-check`, `--schedule-check` (a real launch that waits for a popup), `--menu-bar-only` and
`--language` (saves a language for the next launch, then quits).

## Project structure

```
Dayglim/
├── App/          App entry and delegate (including dayglim:// links), AppModel (state + actions), root split view, sidebar,
│                 menu commands, Debug snapshot and launch-check runner
├── Core/         Design system (spacing, type, colours, card/hover styles), persistence, sidebar items
├── Models/       SwiftData models (Reminder, ReminderLog, Habit, HabitEntry) and value types
│                 (ReminderSchedule, ReminderDraft, HabitDraft, categories, templates, preferences,
│                 menu bar status, key combos, smart timing rules, backup format and CSV export)
├── Services/     RecurrenceEngine, NotificationPlanner, InsightsCalculator, HabitProgress,
│                 ReminderPopupCenter, NotificationService, SoundService, LaunchAtLoginService, MenuBarController,
│                 HotKeyService, PresenceMonitor, WidgetBridge, BackupService, stores, sample data
├── Pixels/       The pixel art: friends, card scenes and the six moving views, with the same maths as `Windows/src/Dayglim.Core`
├── Features/     Today, Reminders, Habits, Schedule, Insights (Report), Settings, Alerts, MenuBar
├── Components/   Reusable views: SymbolTile, ProgressRing, StatTile,
│                 SectionHeader/PageHeader, WeekdayPicker, TileLayout,
│                 ShortcutRecorder, WindowAccessor, empty states; PopupSurface and
│                 PopupControls (the look shared by the cards, the panel and the update window)
├── Intents/      Shortcuts and Siri actions (App Intents), their parameter types and phrases
├── Resources/    Asset catalog (app icon, made for both apps by `scripts/make-app-icon.py`; accent colour)
└── Utilities/    Date and formatting helpers
DayglimShared/    Compiled into both the app and the widget extension: categories, habit
                  colours, WidgetSnapshot (what widgets show, plus the "what's next" rule),
                  the shared folder store, widget button actions, widget layouts, deep links
                  and `Localizable.xcstrings`, every text with its Bangla translation
DayglimWidgets/   The WidgetKit extension: Today and Habits widgets and their timeline
DayglimUpdater/   The XPC service that puts a new version in the old one's place
DayglimTests/     XCTest suites for scheduling, validation, streaks, planning, insights,
                  menu bar status, shortcuts, smart timing, widget snapshots and backups
Config/           Entitlements (App Sandbox, App Group) and Info.plist additions
                  (dayglim:// scheme, widget extension point)
```

**Names that stay.** The bundle identifier, the Swift module, the data store, the backup format, one
link scheme and one Shortcuts action keep the app's first name. People's reminders, backups and
shortcuts are found by them, so don't rename them.

**Architecture.** Views are declarative and send user actions to `AppModel`. `AppModel` calls
the stores (`ReminderStore`, `HabitStore`) for persistence and `ReminderPopupCenter`
or `NotificationService` for delivery. Scheduling, validation, streak and analytics rules are plain Swift value types
(Foundation only) in `Models/` and `Services/`, so they can be unit tested without UI.
Editors work on drafts (`ReminderDraft`, `HabitDraft`) and only write to SwiftData on Save.
History (`ReminderLog`) is kept when a reminder is deleted, so the report stays accurate.

## Manual test checklist

- [ ] Navigation: every sidebar item, ⌘1–⌘6, and Settings (⌘,) open the right screen
- [ ] Create a reminder with each repeat type, edit it, disable it and delete it
- [ ] Validation: empty title, no days selected, an end time before the start time, a one-time date in the past
- [ ] With a report: mark done, skip and clear answers from the day's ribbon, Schedule and the panel
- [ ] Switch between **Just remind me** and **Keep a report**: the Report page, ticks and the card's buttons come and go, and old answers are still there
- [ ] Set a reminder a minute ahead and switch to another app: its card animates in at the corner you chose, your typing isn't interrupted, and it leaves after 5 seconds
- [ ] Point at a card: it waits, shows **Done** and **Later**, and the first click works. With the pointer already resting there, it still leaves
- [ ] A reminder with **Wait until I answer** stays until it's answered
- [ ] Give a friend the day off on Today and in the panel: nothing of theirs comes until tomorrow
- [ ] Keep typing across a reminder's time: its card appears once you stop, or after a minute
- [ ] **Start** on an eye break: the countdown covers every display, Esc stops it, and finishing counts a break and returns you to the app you were in
- [ ] Pause for 30 minutes, quit and reopen Dayglim: it's still paused, and reminders start again on time
- [ ] Popups in full screen (with holding turned off), on a second display and on another Space
- [ ] Settings → Reminders → **macOS notification**: allow it, **Send Test Notification**, then use the buttons under **Options**. Switch back to popups and check only the popup arrives
- [ ] Settings → Animation → **Preview** each style; check that Reduce Motion is respected
- [ ] Settings → General → Language → **বাংলা** → **Reopen Now**: Dayglim closes, opens again in Bangla, and reminders keep coming. Switch back the same way
- [ ] Light, dark and system appearance
- [ ] Resize the window from the minimum size (920×620) to full screen; Today and Report rearrange
- [ ] Menu bar: the picture is whoever comes next; each **Menu bar shows** option updates the label; the minutes count down
- [ ] Quiet hours around the current time: Today, the panel and the menu bar say so, a new reminder warns, and **Turn off quiet hours** brings popups back
- [ ] Panel: the next reminder counts down each minute, and a friend's picture gives them the day off on Today too
- [ ] Today and Schedule: a reminder still ahead can be moved or skipped, not ticked; with a report, the tick appears when its time comes
- [ ] Right-click the menu bar item: Open Dayglim, New Reminder, Settings and Quit
- [ ] Press ⌃⌥D in another app to open and close the panel; record a new shortcut; try one another app already uses
- [ ] Turn off **Show Dock icon**, quit and relaunch: no Dock icon or window; Open Dayglim from the panel works
- [ ] Smart timing: lock the Mac across a reminder's time; on unlock, a minute later, that reminder's card pops up
- [ ] Set **Away after** to 2 minutes and leave the Mac untouched: the panel says reminders are on hold; touch the mouse and Today's time without a break restarts, with one more break, if you were gone 5+ minutes
- [ ] Present full screen (Keynote, or a video in full screen) for over 20 seconds: reminders are held; leaving full screen brings them back
- [ ] Step away across an eye-break reminder for 5+ minutes: it doesn't pop up, and with a report it's marked done
- [ ] Widgets (with your team set): add Today (each size) and Habits; click Done and a habit; Today in Dayglim updates within a second
- [ ] Quit Dayglim, click Done in the widget, relaunch: the reminder is done
- [ ] Shortcuts app: find the Dayglim actions; run What's Next and Complete Next Reminder with a category
- [ ] Siri: "What's next in Dayglim", "Log Hydration in Dayglim", "Log *habit name* in Dayglim"
- [ ] Terminal: `open dayglim://habits` opens Habits in the existing window
- [ ] Back Up Now, then Erase all data, then Restore that file with **Replace**: everything is back, including history
- [ ] Restore the same file again with **Add what's missing**: it says there's nothing to add
- [ ] Restore a file that isn't a backup (any .json): a clear message, nothing changes
- [ ] Export reminder and habit history and open both in Numbers or Excel
- [ ] Automatic backups: after launch, **Show in Finder** shows today's backup
- [ ] First launch (delete the app's container, or delete `hasSeenWelcome` from its settings with no data): the welcome appears, and finishing it adds the chosen reminders
- [ ] Dayglim → About Dayglim shows the version and build
- [ ] Publish a version higher than the installed one, then reopen Dayglim: within a few seconds the update popup appears, and Update Now installs it and opens it again
- [ ] Skip This Version: it isn't shown again until a newer one, or Check for Updates…
- [ ] With macOS notifications chosen, turn Dayglim off in System Settings: Today and the menu bar panel show "Notifications are blocked", and the card goes away when you turn them back on and return to Dayglim
- [ ] Set the alert style to Banners: Today shows the Persistent tip; Not Now hides it
- [ ] VoiceOver (⌘F5): every button on Today, Habits and Schedule is announced by name, and VO-Space on a month day opens it
- [ ] Full Keyboard Access (System Settings → Keyboard): Tab reaches the month days and the row buttons
- [ ] The downloaded `Dayglim.dmg` installs and opens after **Open Anyway**

## Website

The website is in `site`: plain HTML, CSS and JavaScript with no build step. Vercel puts every push to `main` online.
