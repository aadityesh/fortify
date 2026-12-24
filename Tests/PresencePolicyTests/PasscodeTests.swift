import XCTest
@testable import PresencePolicy

final class PasscodeTests: XCTestCase {
    func testDigitPINsTakeOnlyDigits() {
        XCTAssertTrue(Passcode.accepts("7", letters: false))
        XCTAssertFalse(Passcode.accepts("a", letters: false))
    }

    func testPasscodesTakeASCIILettersAndDigits() {
        XCTAssertTrue(Passcode.accepts("a", letters: true))
        XCTAssertTrue(Passcode.accepts("Z", letters: true))
        XCTAssertTrue(Passcode.accepts("4", letters: true))
        XCTAssertFalse(Passcode.accepts("é", letters: true))
        XCTAssertFalse(Passcode.accepts(" ", letters: true))
        XCTAssertFalse(Passcode.accepts("-", letters: true))
    }

    func testCapitalsDontMatter() {
        XCTAssertEqual(Passcode.normalized("Blue42CAT"), "blue42cat")
        // Digit PINs are unchanged, so existing PINs still match.
        XCTAssertEqual(Passcode.normalized("0420"), "0420")
    }

    func testPasscodeLength() {
        XCTAssertFalse(Passcode.isValid("abc12"))
        XCTAssertTrue(Passcode.isValid("abc123"))
        XCTAssertTrue(Passcode.isValid("abcdef123456"))
        XCTAssertFalse(Passcode.isValid("abcdef1234567"))
        XCTAssertFalse(Passcode.isValid("abc 123"))
    }

    func testSummary() {
        XCTAssertEqual(Passcode.summary(length: 4, letters: false), "4 digits")
        XCTAssertEqual(Passcode.summary(length: 9, letters: true), "9 letters and numbers")
        XCTAssertTrue(Passcode.hasLetters("12a4"))
        XCTAssertFalse(Passcode.hasLetters("1234"))
    }
}

final class FailedUnlockTests: XCTestCase {
    func testNewestFirstAndCapped() {
        let start = Date(timeIntervalSince1970: 0)
        var list: [FailedUnlock] = []
        for second in 0..<25 {
            list = FailedUnlock.adding(FailedUnlock(date: start + Double(second), app: "App \(second)"), to: list)
        }
        XCTAssertEqual(list.count, FailedUnlock.limit)
        XCTAssertEqual(list.first?.app, "App 24")
        XCTAssertEqual(list.last?.app, "App 5")
    }

    func testRoundTripsThroughJSON() throws {
        let list = [FailedUnlock(date: Date(timeIntervalSince1970: 1_000), app: "Mail")]
        let decoded = try JSONDecoder().decode([FailedUnlock].self, from: JSONEncoder().encode(list))
        XCTAssertEqual(decoded, list)
    }
}
