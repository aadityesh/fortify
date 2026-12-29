import XCTest
@testable import PresencePolicy

final class ReleaseNotesTests: XCTestCase {
    // MARK: Version order

    func testVersionsCompareNumerically() {
        XCTAssertEqual(WhatsNew.compare("2.10", "2.9"), .orderedDescending)
        XCTAssertEqual(WhatsNew.compare("2.0", "2.0.0"), .orderedSame)
        XCTAssertEqual(WhatsNew.compare("1.0.1", "2.0.0"), .orderedAscending)
        XCTAssertEqual(WhatsNew.compare("2.0.1", "2.0"), .orderedDescending)
    }

    // MARK: When What's New shows

    func testShowsAfterUpdatingFromOneDotX() {
        // 1.x never recorded a version, but the Mac is set up.
        XCTAssertTrue(WhatsNew.shouldShow(current: "2.0.0", lastSeen: nil, isSetUp: true, notesVersion: "2.0.0"))
    }

    func testShowsAfterAnUpdate() {
        XCTAssertTrue(WhatsNew.shouldShow(current: "2.1.0", lastSeen: "2.0.0", isSetUp: true, notesVersion: "2.1.0"))
    }

    func testNotOnAFreshInstall() {
        XCTAssertFalse(WhatsNew.shouldShow(current: "2.0.0", lastSeen: nil, isSetUp: false, notesVersion: "2.0.0"))
    }

    func testNotTwiceForTheSameVersion() {
        XCTAssertFalse(WhatsNew.shouldShow(current: "2.0.0", lastSeen: "2.0.0", isSetUp: true, notesVersion: "2.0.0"))
    }

    func testNotAfterGoingBackToAnOlderVersion() {
        XCTAssertFalse(WhatsNew.shouldShow(current: "2.0.0", lastSeen: "2.1.0", isSetUp: true, notesVersion: "2.0.0"))
    }

    func testNotWithNotesLeftFromAnotherRelease() {
        XCTAssertFalse(WhatsNew.shouldShow(current: "2.1.0", lastSeen: "2.0.0", isSetUp: true, notesVersion: "2.0.0"))
        XCTAssertFalse(WhatsNew.shouldShow(current: "2.1.0", lastSeen: "2.0.0", isSetUp: true, notesVersion: nil))
    }

    // MARK: The bundled notes

    func testBundledNotesDecodeAndMatchTheAppVersion() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/WhatsNew.json"))
        let notes = try XCTUnwrap(ReleaseNotes.decode(data))
        XCTAssertFalse(notes.features.isEmpty)
        XCTAssertFalse(notes.summary.isEmpty)
        for feature in notes.features {
            XCTAssertFalse(feature.title.isEmpty)
            XCTAssertFalse(feature.detail.isEmpty)
            XCTAssertFalse(feature.symbol.isEmpty)
        }
        // The notes must describe the version being built, or the app hides them.
        let project = try String(contentsOf: root.appendingPathComponent("AppLock.xcodeproj/project.pbxproj"), encoding: .utf8)
        XCTAssertTrue(project.contains("MARKETING_VERSION = \(notes.version);"),
                      "WhatsNew.json is for \(notes.version), but the project builds another version")
    }
}
