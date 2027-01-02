import XCTest
@testable import PresencePolicy

final class AwayLockTests: XCTestCase {
    func testDefaultIsFiveMinutes() {
        XCTAssertEqual(AwayLock.standard, 300)
        XCTAssertTrue(AwayLock.isPreset(AwayLock.standard))
    }

    func testIsDue() {
        XCTAssertFalse(AwayLock.isDue(idleSeconds: 100_000, after: 0), "Never")
        XCTAssertFalse(AwayLock.isDue(idleSeconds: 299, after: 300))
        XCTAssertTrue(AwayLock.isDue(idleSeconds: 300, after: 300))
    }

    func testACallCountsAsBeingThere() {
        // No call seen: only input counts.
        XCTAssertEqual(AwayLock.awaySeconds(sinceInput: 600, sinceCall: nil), 600)
        // On a call now: not away, however long since the last input.
        XCTAssertEqual(AwayLock.awaySeconds(sinceInput: 3600, sinceCall: 0), 0)
        XCTAssertFalse(AwayLock.isDue(idleSeconds: AwayLock.awaySeconds(sinceInput: 3600, sinceCall: 0), after: 300))
        // The call ended 2 minutes ago: the away time restarts from then.
        XCTAssertEqual(AwayLock.awaySeconds(sinceInput: 900, sinceCall: 120), 120)
        // Input since the call: input counts.
        XCTAssertEqual(AwayLock.awaySeconds(sinceInput: 30, sinceCall: 400), 30)
        // Away for the full time after the call: locks.
        XCTAssertTrue(AwayLock.isDue(idleSeconds: AwayLock.awaySeconds(sinceInput: 1200, sinceCall: 300), after: 300))
    }

    func testCustomMinutesAreKeptInRange() {
        XCTAssertEqual(AwayLock.customSeconds(minutes: 12), 720)
        XCTAssertEqual(AwayLock.customSeconds(minutes: 0), 60)
        XCTAssertEqual(AwayLock.customSeconds(minutes: -5), 60)
        XCTAssertEqual(AwayLock.customSeconds(minutes: 99_999), 1440 * 60)
        XCTAssertFalse(AwayLock.isPreset(720))
    }

    func testTitles() {
        XCTAssertEqual(AwayLock.title(0), "Never")
        XCTAssertEqual(AwayLock.title(300), "After 5 minutes")
        XCTAssertEqual(AwayLock.title(720), "After 12 minutes")
        XCTAssertEqual(AwayLock.title(3600), "After 1 hour")
        XCTAssertEqual(DurationText.text(30), "30 seconds")
        XCTAssertEqual(DurationText.text(5400), "90 minutes")
    }
}
