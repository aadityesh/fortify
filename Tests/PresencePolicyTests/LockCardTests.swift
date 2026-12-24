import XCTest
@testable import PresencePolicy

final class LockCardTests: XCTestCase {
    func testMessageIsTrimmedToOneLine() {
        XCTAssertEqual(LockCard.cleaned("  Ask Aadi first \n"), "Ask Aadi first")
        XCTAssertEqual(LockCard.cleaned("Ask\nAadi"), "Ask Aadi")
        XCTAssertEqual(LockCard.cleaned("   "), "")
    }

    func testMessageIsCutToTheLimit() {
        let long = String(repeating: "a", count: 100)
        XCTAssertEqual(LockCard.cleaned(long).count, LockCard.messageLimit)
    }

    func testTitleHidesTheAppWhenAsked() {
        XCTAssertEqual(LockCard.title(appName: "WhatsApp", showsApp: true), "WhatsApp is locked")
        XCTAssertEqual(LockCard.title(appName: "WhatsApp", showsApp: false), "This app is locked")
    }
}
