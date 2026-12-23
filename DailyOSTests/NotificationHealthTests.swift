#if canImport(UserNotifications)
import UserNotifications
import XCTest
@testable import DailyOS

final class NotificationHealthTests: XCTestCase {
    private func health(_ status: UNAuthorizationStatus, _ style: UNAlertStyle = .alert, app: Bool = true) -> NotificationHealth {
        NotificationHealth.evaluate(delivery: .system, status: status, alertStyle: style, enabledInApp: app)
    }

    func testPermissionComesFirst() {
        XCTAssertEqual(health(.notDetermined), .notAsked)
        XCTAssertEqual(health(.denied, .alert, app: false), .denied)
        XCTAssertEqual(health(.authorized, .alert, app: false), .offInApp)
    }

    func testPopupsNeedNoPermission() {
        for status in [UNAuthorizationStatus.notDetermined, .denied, .authorized] {
            XCTAssertEqual(NotificationHealth.evaluate(delivery: .popup, status: status, alertStyle: .none, enabledInApp: true), .ready)
        }
        XCTAssertEqual(NotificationHealth.evaluate(delivery: .popup, status: .authorized, alertStyle: .alert, enabledInApp: false), .offInApp)
    }

    func testAlertStyle() {
        XCTAssertEqual(health(.authorized, .alert), .ready)
        XCTAssertEqual(health(.provisional, .alert), .ready)
        XCTAssertEqual(health(.authorized, .banner), .banners)
        XCTAssertEqual(health(.authorized, .none), .silenced)
    }

    func testOnlyRealProblemsBlock() {
        XCTAssertTrue(NotificationHealth.notAsked.isBlocking)
        XCTAssertTrue(NotificationHealth.denied.isBlocking)
        XCTAssertTrue(NotificationHealth.silenced.isBlocking)
        XCTAssertTrue(NotificationHealth.offInApp.isBlocking)
        XCTAssertFalse(NotificationHealth.banners.isBlocking)
        XCTAssertFalse(NotificationHealth.ready.isBlocking)
        XCTAssertNil(NotificationHealth.ready.actionTitle)
        XCTAssertEqual(NotificationHealth.notAsked.actionTitle, "Allow Notifications")
    }
}
#endif
