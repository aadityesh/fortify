import XCTest
@testable import PresencePolicy

final class PluralTests: XCTestCase {
    func testOneIsSingular() {
        XCTAssertEqual(Plural.count(1, "app"), "1 app")
        XCTAssertEqual(Plural.count(1, "second"), "1 second")
    }

    func testZeroAndManyArePlural() {
        XCTAssertEqual(Plural.count(0, "app"), "0 apps")
        XCTAssertEqual(Plural.count(2, "app"), "2 apps")
        XCTAssertEqual(Plural.count(30, "second"), "30 seconds")
    }

    func testIrregularPlural() {
        XCTAssertEqual(Plural.count(1, "entry", plural: "entries"), "1 entry")
        XCTAssertEqual(Plural.count(3, "entry", plural: "entries"), "3 entries")
    }
}
