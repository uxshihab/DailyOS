import XCTest
@testable import DailyOS

final class PresenceTrackerTests: XCTestCase {
    private let settings = SmartTimingSettings()
    private let start = TestCalendar.date(2026, 12, 21, 9, 0)

    private func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    private func sample(_ minutes: Double, idle: Double = 0, locked: Bool = false, asleep: Bool = false,
                        fullScreen: Bool = false, mirroring: Bool = false) -> PresenceSample {
        PresenceSample(date: at(minutes), idleSeconds: idle * 60, isLocked: locked, isAsleep: asleep,
                       isFullScreen: fullScreen, isMirroring: mirroring)
    }

    func testIdleHoldStartsAtLastInputAndEndsWithBreak() {
        var tracker = PresenceTracker()
        XCTAssertEqual(tracker.update(sample(0), settings: settings), [])
        XCTAssertEqual(tracker.activeSince, at(0))

        XCTAssertEqual(tracker.update(sample(10, idle: 4), settings: settings), [], "Under the 5 minute threshold")
        XCTAssertEqual(tracker.update(sample(11, idle: 5), settings: settings), [.holdStarted(.away, at(11))], "Starts when detected")
        XCTAssertEqual(tracker.holdReason, .away)
        XCTAssertNil(tracker.activeSince)

        let events = tracker.update(sample(30), settings: settings)
        XCTAssertEqual(events, [.breakEnded(BreakPeriod(start: at(6), end: at(30))),
                                .holdEnded(HoldPeriod(reason: .away, start: at(11), end: at(30)))],
                       "The break counts from the last input; the hold from when it was detected")
        XCTAssertNil(tracker.holdReason)
        XCTAssertEqual(tracker.activeSince, at(30))
    }

    func testLockHoldsImmediatelyAndShortAbsenceIsNotABreak() {
        var tracker = PresenceTracker()
        _ = tracker.update(sample(0), settings: settings)
        XCTAssertEqual(tracker.update(sample(10, idle: 0.5, locked: true), settings: settings),
                       [.holdStarted(.locked, at(10))])
        let events = tracker.update(sample(12), settings: settings)
        XCTAssertEqual(events, [.holdEnded(HoldPeriod(reason: .locked, start: at(10), end: at(12)))],
                       "2.5 minutes away is shorter than a 5 minute break")
        XCTAssertEqual(tracker.activeSince, at(0), "No break, so the active stretch continues")
    }

    func testFullScreenNeedsGracePeriod() {
        var tracker = PresenceTracker()
        XCTAssertEqual(tracker.update(sample(0, fullScreen: true), settings: settings), [])
        XCTAssertEqual(tracker.update(sample(0.25, fullScreen: true), settings: settings), [], "15 s is within the grace period")
        XCTAssertEqual(tracker.update(sample(0.5, fullScreen: true), settings: settings), [.holdStarted(.fullScreen, at(0.5))])
        XCTAssertEqual(tracker.update(sample(20), settings: settings),
                       [.holdEnded(HoldPeriod(reason: .fullScreen, start: at(0.5), end: at(20)))])
    }

    func testBriefFullScreenNeverHolds() {
        var tracker = PresenceTracker()
        _ = tracker.update(sample(0, fullScreen: true), settings: settings)
        XCTAssertEqual(tracker.update(sample(0.2), settings: settings), [])
        XCTAssertEqual(tracker.update(sample(0.4, fullScreen: true), settings: settings), [])
        XCTAssertNil(tracker.holdReason)
    }

    func testMirroringTakesPriorityAndReasonChanges() {
        var tracker = PresenceTracker()
        _ = tracker.update(sample(0, fullScreen: true, mirroring: true), settings: settings)
        XCTAssertEqual(tracker.update(sample(1, fullScreen: true, mirroring: true), settings: settings),
                       [.holdStarted(.mirroring, at(1))])
        XCTAssertEqual(tracker.update(sample(2, idle: 0, locked: true, mirroring: true), settings: settings),
                       [.holdChanged(.locked)])
    }

    func testDisabledSettingsDoNotHoldButStillTrackBreaks() {
        var off = settings
        off.holdWhenAway = false
        off.holdInFullScreen = false
        var tracker = PresenceTracker()
        _ = tracker.update(sample(0), settings: off)
        XCTAssertEqual(tracker.update(sample(10, idle: 8), settings: off), [])
        XCTAssertEqual(tracker.update(sample(11, fullScreen: true), settings: off),
                       [.breakEnded(BreakPeriod(start: at(2), end: at(11)))])
        XCTAssertEqual(tracker.update(sample(12, fullScreen: true), settings: off), [])
        XCTAssertNil(tracker.holdReason)
    }
}

final class AwaySignalsTests: XCTestCase {
    private let start = TestCalendar.date(2026, 12, 21, 9, 0)
    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    func testInputEndsAScreenSaverThatNeverSaidItStopped() {
        for signal in [AwaySignals.Signal.screenSaver, .displaysAsleep, .systemAsleep, .otherSession] {
            var signals = AwaySignals()
            signals.set(signal, true, at: start)
            signals.dropEnded(lastInput: at(2), screenIsLocked: false, now: at(60))
            XCTAssertTrue(signals.isAsleep, "The hand leaving the mouse isn't being back")
            signals.dropEnded(lastInput: at(600), screenIsLocked: false, now: at(601))
            XCTAssertFalse(signals.isAsleep, "\(signal)")
        }
    }

    func testStaysAwayWithoutInput() {
        var signals = AwaySignals()
        signals.set(.screenSaver, true, at: start)
        signals.set(.screenSaver, true, at: at(300))
        signals.dropEnded(lastInput: at(-600), screenIsLocked: false, now: at(3600))
        XCTAssertTrue(signals.isAsleep)
        signals.set(.screenSaver, false, at: at(3600))
        XCTAssertFalse(signals.isAsleep)
    }

    func testALockEndsOnlyWhenTheScreenIsUnlocked() {
        var signals = AwaySignals()
        signals.set(.locked, true, at: start)
        signals.dropEnded(lastInput: at(600), screenIsLocked: true, now: at(600))
        XCTAssertTrue(signals.isLocked, "Typing the password")
        signals.dropEnded(lastInput: at(600), screenIsLocked: nil, now: at(600))
        XCTAssertTrue(signals.isLocked, "macOS doesn't say")
        signals.dropEnded(lastInput: at(1), screenIsLocked: false, now: at(1))
        XCTAssertTrue(signals.isLocked, "Announced a moment before macOS reports it")
        signals.dropEnded(lastInput: at(600), screenIsLocked: false, now: at(600))
        XCTAssertFalse(signals.isLocked)
        XCTAssertFalse(signals.isAsleep)
    }
}

final class CatchUpPlannerTests: XCTestCase {
    private let settings = SmartTimingSettings()
    private let start = TestCalendar.date(2026, 12, 21, 9, 0)
    private let water = UUID(), eyes = UUID(), stretch = UUID(), vitamins = UUID()

    private func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    private func candidate(_ id: UUID, _ title: String, _ category: ReminderCategory, at minutes: Double,
                           interval: Int? = nil, resolved: Bool = false, snoozedTo: Double? = nil) -> CatchUpCandidate {
        CatchUpCandidate(key: OccurrenceKey.make(id, at(minutes)), reminderID: id, title: title, category: category,
                         intervalMinutes: interval, date: at(minutes), snoozedUntil: snoozedTo.map(at), isResolved: resolved)
    }

    func testBreakRemindersDuringAwayAreCompletedOthersSummarized() {
        let candidates = [
            candidate(eyes, "20-20-20 eye break", .eyeCare, at: 20, interval: 20),
            candidate(eyes, "20-20-20 eye break", .eyeCare, at: 40, interval: 20),
            candidate(eyes, "20-20-20 eye break", .eyeCare, at: 60, interval: 20),
            candidate(eyes, "20-20-20 eye break", .eyeCare, at: 80, interval: 20),
            candidate(water, "Drink water", .hydration, at: 30, interval: 60),
            candidate(vitamins, "Take vitamins", .personalCare, at: 35, resolved: true),
        ]
        let hold = HoldPeriod(reason: .locked, start: at(10), end: at(50))
        let breakPeriod = BreakPeriod(start: at(10), end: at(50))
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: breakPeriod, settings: settings)

        XCTAssertEqual(plan.autoComplete.map(\.date), [at(20), at(40), at(60)],
                       "Due during the break, plus 1:00 which is within 15 min (75% of 20) of returning")
        XCTAssertEqual(plan.summarize.map(\.title), ["Drink water"])
    }

    func testSummaryKeepsLatestPerReminderWithinWindow() {
        let candidates = [
            candidate(water, "Drink water", .hydration, at: 30),
            candidate(water, "Drink water", .hydration, at: 90),
            candidate(stretch, "Stand up", .physicalHealth, at: 60),
            candidate(vitamins, "Take vitamins", .personalCare, at: 120),
        ]
        let hold = HoldPeriod(reason: .fullScreen, start: at(0), end: at(100))
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: nil, settings: settings)
        XCTAssertTrue(plan.autoComplete.isEmpty, "Full screen isn't a break")
        XCTAssertEqual(plan.summarize.map(\.date), [at(60), at(90)], "Latest per reminder, only before the hold ended")
    }

    func testLongHoldOnlySummarizesRecentReminders() {
        let candidates = [candidate(water, "Drink water", .hydration, at: 30),
                          candidate(vitamins, "Take vitamins", .personalCare, at: 400)]
        let hold = HoldPeriod(reason: .asleep, start: at(0), end: at(420))
        var noBreaks = settings
        noBreaks.countAwayAsBreak = false
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: nil, settings: noBreaks)
        XCTAssertEqual(plan.summarize.map(\.title), ["Take vitamins"], "Only the last 3 hours of a 7 hour hold")
    }

    func testAHoldThatCutsACatchUpShortCoversItToo() {
        let candidates = [candidate(water, "Drink water", .hydration, at: 30)]
        // Back at 40 for half a minute, then away again: the catch-up due at 41 never showed.
        let pending = PendingCatchUp(since: at(10), due: at(41))
        let second = HoldPeriod(reason: .locked, start: at(40.5), end: at(60))
        XCTAssertTrue(CatchUpPlanner.plan(candidates: candidates, hold: second, breakPeriod: nil, settings: settings).isEmpty)
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: pending.extending(second), breakPeriod: nil, settings: settings)
        XCTAssertEqual(plan.summarize.map(\.date), [at(30)])
        // Once it has shown, a later hold stands on its own.
        let later = HoldPeriod(reason: .locked, start: at(50), end: at(60))
        XCTAssertEqual(pending.extending(later), later)
    }

    func testSnoozedReminderIsDueAtSnoozeEnd() {
        let candidates = [candidate(water, "Drink water", .hydration, at: 5, snoozedTo: 25)]
        let hold = HoldPeriod(reason: .away, start: at(10), end: at(40))
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: nil, settings: settings)
        XCTAssertEqual(plan.summarize.count, 1)
    }

    func testEachMissedReminderIsTheDefaultAndMatchesTheSummary() {
        XCTAssertEqual(SmartTimingSettings().catchUp, .each)
        let candidates = [candidate(water, "Drink water", .hydration, at: 20),
                          candidate(water, "Drink water", .hydration, at: 30),
                          candidate(vitamins, "Take vitamins", .personalCare, at: 35)]
        let hold = HoldPeriod(reason: .away, start: at(10), end: at(40))
        var summary = settings
        summary.catchUp = .summary
        let each = CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: nil, settings: settings)
        XCTAssertEqual(each.summarize.map(\.date), [at(30), at(35)], "One notification per reminder, its latest time")
        XCTAssertEqual(CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: nil, settings: summary), each)
    }

    func testQuietStyleAndDisabledBreaks() {
        let candidates = [candidate(eyes, "Eye break", .eyeCare, at: 20, interval: 20),
                          candidate(water, "Drink water", .hydration, at: 30)]
        var quiet = settings
        quiet.catchUp = .quiet
        quiet.countAwayAsBreak = false
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: HoldPeriod(reason: .away, start: at(10), end: at(40)),
                                       breakPeriod: BreakPeriod(start: at(10), end: at(40)), settings: quiet)
        XCTAssertTrue(plan.isEmpty)
    }

    func testSummaryText() {
        func names(_ titles: [String]) -> [CatchUpCandidate] {
            titles.map { candidate(UUID(), $0, .hydration, at: 0) }
        }
        XCTAssertEqual(CatchUpPlanner.summary(for: names(["A"]), reason: .away).body, "A")
        XCTAssertEqual(CatchUpPlanner.summary(for: names(["A", "B"]), reason: .away).body, "A and B")
        XCTAssertEqual(CatchUpPlanner.summary(for: names(["A", "B", "C"]), reason: .away).body, "A, B and C")
        XCTAssertEqual(CatchUpPlanner.summary(for: names(["A", "B", "C", "D", "E"]), reason: .away).body, "A, B and 3 more")
        XCTAssertEqual(CatchUpPlanner.summary(for: names(["A"]), reason: .away).title, "While you were away")
        XCTAssertEqual(CatchUpPlanner.summary(for: names(["A"]), reason: .fullScreen).title, "Reminders you missed")
    }

    func testSmartTimingPrefsDefaults() {
        let store = UserDefaults(suiteName: "SmartTimingTests-\(UUID().uuidString)")!
        Prefs.register(in: store)
        XCTAssertEqual(Prefs.smartTiming(from: store), SmartTimingSettings())
    }
}
