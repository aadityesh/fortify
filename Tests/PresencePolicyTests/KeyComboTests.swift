import XCTest
@testable import PresencePolicy

final class KeyComboTests: XCTestCase {
    private let l: UInt32 = 0x25
    private let q: UInt32 = 0x0C

    func testDefaultIsControlCommandL() {
        XCTAssertEqual(KeyCombo.lockAppDefault.display, "⌃⌘L")
        XCTAssertNil(KeyCombo.problem(keyCode: l, modifiers: KeyCombo.lockAppDefault.modifiers))
    }

    func testLockAllDefaultIsControlShiftCommandL() {
        XCTAssertEqual(KeyCombo.lockAllDefault.display, "⌃⇧⌘L")
        XCTAssertNil(KeyCombo.problem(keyCode: l, modifiers: KeyCombo.lockAllDefault.modifiers))
        XCTAssertFalse(KeyCombo.lockAllDefault.sameKeys(as: .lockAppDefault))
    }

    func testMenuKeyIsTheLowercaseCharacter() {
        XCTAssertEqual(KeyCombo.lockAllDefault.menuKey, "l")
        XCTAssertEqual(KeyCombo(keyCode: 0x12, modifiers: [.control, .command], key: "1").menuKey, "1")
        // Keys a menu can't show from a character.
        XCTAssertNil(KeyCombo(keyCode: 0x60, modifiers: [.control, .command], key: "F5").menuKey)
        XCTAssertNil(KeyCombo(keyCode: 0x31, modifiers: [.control, .command], key: "Space").menuKey)
        XCTAssertNil(KeyCombo(keyCode: 0x7B, modifiers: [.control, .command], key: "←").menuKey)
    }

    func testSameKeysIgnoresTheLabel() {
        // Recorded on another keyboard layout, the same key can print differently.
        let relabelled = KeyCombo(keyCode: l, modifiers: [.control, .command], key: "l")
        XCTAssertTrue(relabelled.sameKeys(as: .lockAppDefault))
        XCTAssertFalse(relabelled.sameKeys(as: .lockAllDefault))
        XCTAssertFalse(relabelled.sameKeys(as: nil))
    }

    func testDisplayUsesMenuOrder() {
        let combo = KeyCombo(keyCode: l, modifiers: [.command, .shift, .option, .control], key: "L")
        XCTAssertEqual(combo.display, "⌃⌥⇧⌘L")
    }

    func testCarbonModifierMask() {
        XCTAssertEqual(KeyCombo.lockAppDefault.carbonModifiers, 0x1000 | 0x0100)
        XCTAssertEqual(KeyCombo(keyCode: l, modifiers: [.option, .shift], key: "L").carbonModifiers, 0x0800 | 0x0200)
    }

    func testCombosThatTypeACharacterAreRefused() {
        XCTAssertNotNil(KeyCombo.problem(keyCode: l, modifiers: [.option]))
        XCTAssertNotNil(KeyCombo.problem(keyCode: l, modifiers: [.shift]))
        XCTAssertNotNil(KeyCombo.problem(keyCode: l, modifiers: [.option, .shift]))
        XCTAssertNotNil(KeyCombo.problem(keyCode: l, modifiers: []))
    }

    func testEverydayCommandShortcutsAreRefused() {
        XCTAssertNotNil(KeyCombo.problem(keyCode: q, modifiers: [.command]))
        // Fine once another modifier makes it distinct.
        XCTAssertNil(KeyCombo.problem(keyCode: q, modifiers: [.command, .option]))
    }

    func testCommandLIsAllowedIfChosen() {
        XCTAssertNil(KeyCombo.problem(keyCode: l, modifiers: [.command]))
    }

    func testSurvivesSavingAndTurningOff() throws {
        let saved = try JSONEncoder().encode(KeyCombo.lockAppDefault as KeyCombo?)
        XCTAssertEqual(try JSONDecoder().decode(KeyCombo?.self, from: saved), .lockAppDefault)
        let off = try JSONEncoder().encode(nil as KeyCombo?)
        XCTAssertNil(try JSONDecoder().decode(KeyCombo?.self, from: off))
    }
}
