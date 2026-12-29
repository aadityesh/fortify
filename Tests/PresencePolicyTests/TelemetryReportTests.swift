import XCTest
@testable import PresencePolicy

final class TelemetryReportTests: XCTestCase {
    private func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    func testDaysAreUTC() {
        XCTAssertEqual(TelemetrySchedule.day(of: date("2026-12-24T23:59:59Z")), "2026-12-24")
        XCTAssertEqual(TelemetrySchedule.day(of: date("2026-12-25T00:00:00Z")), "2026-12-25")
    }

    func testOneDailyReportPerDay() {
        let now = date("2026-12-24T10:00:00Z")
        XCTAssertTrue(TelemetrySchedule.isDue(lastSentDay: nil, now: now))
        XCTAssertTrue(TelemetrySchedule.isDue(lastSentDay: "2026-12-23", now: now))
        XCTAssertFalse(TelemetrySchedule.isDue(lastSentDay: "2026-12-24", now: now))
    }

    func testCountsMadeWhileSendingAreKept() {
        let now = ["unlockCardPIN": 5, "wrongPIN": 1, "lockShortcut": 2]
        let sent = ["unlockCardPIN": 3, "wrongPIN": 1]
        XCTAssertEqual(TelemetrySchedule.remaining(now, after: sent), ["unlockCardPIN": 2, "lockShortcut": 2])
    }

    func testReportEncodesValuesAsPlainJSON() throws {
        let report = TelemetryReport(
            kind: .optIn,
            installID: "00000000-0000-4000-8000-000000000000",
            appVersion: "1.0.1",
            build: "3",
            os: "15.2",
            arch: "arm64",
            settings: ["useTouchID": .bool(true), "lockedApps": .int(3), "theme": .text("system")],
            counters: ["unlockCardPIN": 4]
        )
        let data = try JSONEncoder().encode(report)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["kind"] as? String, "opt_in")
        XCTAssertEqual(json["schema"] as? Int, 1)
        let settings = try XCTUnwrap(json["settings"] as? [String: Any])
        XCTAssertEqual(settings["useTouchID"] as? Bool, true)
        XCTAssertEqual(settings["lockedApps"] as? Int, 3)
        XCTAssertEqual(settings["theme"] as? String, "system")
        XCTAssertEqual(try JSONDecoder().decode(TelemetryReport.self, from: data), report)
    }
}
