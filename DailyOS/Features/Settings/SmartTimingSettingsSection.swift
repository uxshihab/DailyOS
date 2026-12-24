import SwiftUI

/// Settings → Smart Timing: when to hold reminders, what counts as a break, and how to catch up.
struct SmartTimingSettingsSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.holdWhenAway) private var holdWhenAway = true
    @AppStorage(Prefs.awayMinutes) private var awayMinutes = 5
    @AppStorage(Prefs.holdInFullScreen) private var holdInFullScreen = true
    @AppStorage(Prefs.holdWhileMirroring) private var holdWhileMirroring = true
    @AppStorage(Prefs.countAwayAsBreak) private var countAwayAsBreak = true
    @AppStorage(Prefs.breakMinutes) private var breakMinutes = 5
    @AppStorage(Prefs.waitWhileTyping) private var waitWhileTyping = true
    @AppStorage(Prefs.catchUpStyle) private var catchUpStyle = CatchUpStyle.each.rawValue

    private var current: SmartTimingSettings {
        SmartTimingSettings(holdWhenAway: holdWhenAway, awayMinutes: awayMinutes, holdInFullScreen: holdInFullScreen,
                            holdWhileMirroring: holdWhileMirroring, countAwayAsBreak: countAwayAsBreak,
                            breakMinutes: breakMinutes, catchUp: CatchUpStyle(rawValue: catchUpStyle) ?? .each)
    }

    var body: some View {
        Section {
            PresenceStatusLine()
            Toggle("Hold reminders while I'm away", isOn: $holdWhenAway)
            Picker("Away after", selection: $awayMinutes) {
                ForEach(SmartTimingSettings.awayOptions, id: \.self) { Text("\($0) minutes without input").tag($0) }
            }
            .disabled(!holdWhenAway)
            Toggle("Hold during full-screen video, calls and presentations", isOn: $holdInFullScreen)
            Toggle("Hold while mirroring a display", isOn: $holdWhileMirroring)
            Toggle("Wait for a gap when I'm typing", isOn: $waitWhileTyping)
            Toggle("Count time away as a break", isOn: $countAwayAsBreak)
            Picker("A break is at least", selection: $breakMinutes) {
                ForEach(SmartTimingSettings.breakOptions, id: \.self) { Text("\($0) minutes").tag($0) }
            }
            .disabled(!countAwayAsBreak)
            Picker("When I'm back", selection: $catchUpStyle) {
                ForEach(CatchUpStyle.allCases) { Text($0.title).tag($0.rawValue) }
            }
        } header: {
            Text("Smart Timing")
        } footer: {
            Text("Away means locked, asleep, the screen saver, or no keyboard or mouse input. Working in an ordinary full-screen window doesn't hold reminders. Eye care and movement reminders that come due during a break count as done. While you type, a popup waits for a gap of 3 seconds, up to a minute.")
        }
        .onChange(of: current) { _, _ in app.applySmartTimingSettings() }
    }
}

/// "At your Mac for 42 min", or why reminders are on hold. Used in Settings and the panel.
struct PresenceStatusLine: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let pause = app.pauseText {
                Label("Reminders paused \(pause)", systemImage: "pause.circle.fill")
                    .foregroundStyle(.secondary)
            } else if let hold = app.holdReason {
                Label("Reminders on hold \(hold.phrase)", systemImage: "pause.circle.fill")
                    .foregroundStyle(.secondary)
            } else if let since = app.activeSince {
                let minutes = max(Int(context.date.timeIntervalSince(since) / 60), 0)
                Label(minutes < 1 ? String(localized: "At your Mac") : String(localized: "At your Mac for \(Formatters.duration(minutes: minutes))"),
                      systemImage: minutes >= 90 ? "figure.stand" : "desktopcomputer")
                    .foregroundStyle(minutes >= 90 ? Color.orange : Color.secondary)
                    .help(minutes >= 90 ? String(localized: "It's been a while since your last break") : String(localized: "Time since your last break"))
            }
        }
        .font(.caption)
    }
}
