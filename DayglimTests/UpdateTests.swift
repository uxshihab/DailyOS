import XCTest
@testable import DailyOS

final class UpdateTests: XCTestCase {
    private func release(_ tag: String, draft: Bool = false, prerelease: Bool = false,
                         assets: String = #"[{"name": "Dayglim.dmg", "browser_download_url": "https://github.com/o/r/releases/download/v1/Dayglim.dmg", "size": 4200000}]"#) -> ReleaseInfo {
        let json = """
        {"tag_name": "\(tag)", "name": "Dayglim \(tag)", "body": "## What's new\\n- Faster", "html_url": "https://github.com/o/r/releases/tag/\(tag)",
         "published_at": "2026-12-23T10:00:00Z", "draft": \(draft), "prerelease": \(prerelease), "assets": \(assets), "author": {"login": "x"}}
        """
        return try! ReleaseInfo.decode(Data(json.utf8))
    }

    func testVersionComparison() {
        XCTAssertLessThan(AppVersion("1.0.0")!, AppVersion("v1.0.1")!)
        XCTAssertLessThan(AppVersion("1.9")!, AppVersion("1.10")!)
        XCTAssertEqual(AppVersion("1.2"), AppVersion("1.2.0"))
        XCTAssertEqual(AppVersion("v2.0.0-beta")?.description, "2")
        XCTAssertEqual(AppVersion("1.0.0 (34)"), AppVersion("1"))
        XCTAssertNil(AppVersion("latest"))
        XCTAssertNil(AppVersion(""))
    }

    func testDecodesGitHubRelease() {
        let info = release("v1.1.0")
        XCTAssertEqual(info.version, AppVersion("1.1"))
        XCTAssertEqual(info.diskImage?.name, "Dayglim.dmg")
        XCTAssertEqual(info.diskImage?.size, 4_200_000)
        XCTAssertEqual(info.notes, "## What's new\n- Faster")
        XCTAssertEqual(info.publishedAt, TestCalendar.date(2026, 12, 23, 10))
        XCTAssertNil(release("v1.1.0", assets: "[]").diskImage)
    }

    func testDecision() {
        XCTAssertEqual(UpdatePolicy.decide(current: "1.0.0", release: release("v1.1.0"), skippedVersion: nil), .available(release("v1.1.0")))
        XCTAssertEqual(UpdatePolicy.decide(current: "1.1.0", release: release("v1.1.0"), skippedVersion: nil), .upToDate)
        XCTAssertEqual(UpdatePolicy.decide(current: "1.2.0", release: release("v1.1.0"), skippedVersion: nil), .upToDate)
        XCTAssertEqual(UpdatePolicy.decide(current: "1.0.0", release: release("v1.1.0"), skippedVersion: "1.1"), .skipped(release("v1.1.0")))
        XCTAssertEqual(UpdatePolicy.decide(current: "1.0.0", release: release("v1.2.0"), skippedVersion: "1.1"), .available(release("v1.2.0")),
                       "Skipping one version doesn't skip the next")
        XCTAssertEqual(UpdatePolicy.decide(current: "1.0.0", release: release("v1.1.0", prerelease: true), skippedVersion: nil), .upToDate)
        XCTAssertEqual(UpdatePolicy.decide(current: "1.0.0", release: release("nightly"), skippedVersion: nil), .upToDate)
    }

    func testNewestOfSeveralRepositories() {
        XCTAssertNil(UpdatePolicy.newest([]))
        let old = release("v1.1.0"), new = release("v1.10.0"), building = release("v2.0.0", assets: "[]")
        XCTAssertEqual(UpdatePolicy.newest([old, new]), new)
        XCTAssertEqual(UpdatePolicy.newest([new, old]), new)
        XCTAssertEqual(UpdatePolicy.newest([release("nightly"), old]), old)
        // Published, but its disk image isn't attached yet.
        XCTAssertEqual(UpdatePolicy.newest([building, old]), old)
        XCTAssertEqual(UpdatePolicy.decide(current: "1.0.0", release: building, skippedVersion: nil), .upToDate)
    }

    func testSchedule() {
        let now = TestCalendar.date(2026, 12, 23, 12)
        XCTAssertTrue(UpdatePolicy.isCheckDue(lastCheck: nil, now: now))
        XCTAssertFalse(UpdatePolicy.isCheckDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(UpdatePolicy.isCheckDue(lastCheck: now.addingTimeInterval(-25 * 3600), now: now))
        XCTAssertTrue(UpdatePolicy.isCheckDue(lastCheck: now.addingTimeInterval(3600), now: now), "A clock set back still checks")

        XCTAssertTrue(UpdatePolicy.shouldPrompt(version: "1.1", remindLaterVersion: nil, remindLaterUntil: nil, now: now))
        XCTAssertFalse(UpdatePolicy.shouldPrompt(version: "1.1", remindLaterVersion: "1.1", remindLaterUntil: now.addingTimeInterval(60), now: now))
        XCTAssertTrue(UpdatePolicy.shouldPrompt(version: "1.2", remindLaterVersion: "1.1", remindLaterUntil: now.addingTimeInterval(60), now: now))
        XCTAssertTrue(UpdatePolicy.shouldPrompt(version: "1.1", remindLaterVersion: "1.1", remindLaterUntil: now.addingTimeInterval(-60), now: now))
    }

    func testOnlyOwnReleaseDownloadsAreTrusted() {
        func trusted(_ text: String) -> Bool {
            UpdatePolicy.isTrustedDownload(URL(string: text)!, repository: "uxshihab/DailyOS-Releases")
        }
        XCTAssertTrue(trusted("https://github.com/uxshihab/DailyOS-Releases/releases/download/v1.2.0/Dayglim.dmg"))
        XCTAssertFalse(trusted("http://github.com/uxshihab/DailyOS-Releases/releases/download/v1.2.0/Dayglim.dmg"))
        XCTAssertFalse(trusted("https://github.com/other/DailyOS-Releases/releases/download/v1.2.0/Dayglim.dmg"))
        XCTAssertFalse(trusted("https://github.com.evil.example/uxshihab/DailyOS-Releases/releases/download/v1/Dayglim.dmg"))
        XCTAssertFalse(trusted("https://github.com/uxshihab/DailyOS-Releases/releases/download/../../../../other/x.dmg"))
    }

    func testReleaseNotesStopBeforeInstall() {
        XCTAssertEqual(ReleaseNotes.lines("## What's new\r\n\r\n- Faster\n* **Bold** idea\nPlain\n\n## Install\n1. Drag"),
                       [.heading("What's new"), .bullet("Faster"), .bullet("**Bold** idea"), .text("Plain")])
        XCTAssertEqual(ReleaseNotes.lines(""), [])
    }

    func testOpeningTheWindowLooksAgainSoonerThanTheTimer() {
        let now = Date()
        func isDue(_ minutes: Double) -> Bool {
            UpdatePolicy.isCheckDue(lastCheck: now.addingTimeInterval(-minutes * 60), now: now, interval: UpdatePolicy.intervalWhenOpened)
        }
        XCTAssertFalse(isDue(2))
        XCTAssertTrue(isDue(11))
    }

    func testRepositoryName() {
        XCTAssertTrue(UpdatePolicy.isValidRepository("uxshihab/DailyOS-Releases"))
        XCTAssertFalse(UpdatePolicy.isValidRepository("Dayglim"))
        XCTAssertFalse(UpdatePolicy.isValidRepository("a/b/c"))
        XCTAssertFalse(UpdatePolicy.isValidRepository("a/b?x=1"))
    }

    func testTheOldCopyIsFoundOnlyWhereItCanBeOpened() {
        func found(_ paths: String...) -> String? { OldCopy.find(among: paths.map { URL(fileURLWithPath: $0) })?.path }
        XCTAssertEqual(found("/Applications/Dayglim.app", "/Applications/DailyOS.app"), "/Applications/DailyOS.app")
        XCTAssertNil(found("/Applications/Dayglim.app"))
        XCTAssertNil(found("/Users/someone/.Trash/DailyOS.app", "/Volumes/DailyOS/DailyOS.app"))
    }

    func testOnlyAnOlderCopyIsAskedToQuit() {
        XCTAssertTrue(OldCopy.isOlder(name: "DailyOS.app", version: nil, than: "1.4.1"))
        XCTAssertTrue(OldCopy.isOlder(name: "DailyOS 2.app", version: "1.1.0", than: "1.4.1"))
        XCTAssertTrue(OldCopy.isOlder(name: "Dayglim.app", version: "1.9.0", than: "1.10.0"))
        XCTAssertFalse(OldCopy.isOlder(name: "Dayglim.app", version: "1.4.1", than: "1.4.1"))
        XCTAssertFalse(OldCopy.isOlder(name: "Dayglim.app", version: "1.5.0", than: "1.4.1"))
        XCTAssertFalse(OldCopy.isOlder(name: "Dayglim 2.app", version: nil, than: "1.4.1"))
    }

    func testRemindersFromMacOSAreToldApart() {
        let id = UUID()
        XCTAssertTrue(NotificationService.isReminder(NotificationPlanner.identifier(for: id, occurrence: .now)))
        XCTAssertTrue(NotificationService.isReminder(NotificationPlanner.snoozeIdentifier(for: id, occurrence: .now)))
        XCTAssertTrue(NotificationService.isReminder(NotificationService.catchUpPrefix + "x"))
        XCTAssertFalse(NotificationService.isReminder(NotificationService.weeklyIdentifier))
        XCTAssertFalse(NotificationService.isReminder("test.x"))
    }
}
