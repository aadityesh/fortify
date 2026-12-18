import XCTest
@testable import PresencePolicy

final class LockRulesTests: XCTestCase {
    private let slack = "com.tinyspeck.slackmacgap"
    private let mail = "com.apple.mail"

    // MARK: Resolving

    func testNewInstallUsesStandardSettings() {
        let rules = LockRules()
        XCTAssertEqual(rules.global, .standard)
        XCTAssertEqual(rules.settings(for: slack), .standard)
        XCTAssertEqual(LockSettings.standard.relockWhenLeaving, true)
        XCTAssertEqual(LockSettings.standard.fullScreenUnlockDuration, 300)
        XCTAssertEqual(LockSettings.standard.useTouchID, true)
    }

    func testAppWithoutBundleIDUsesGlobalSettings() {
        var rules = LockRules()
        rules.global.useTouchID = false
        XCTAssertEqual(rules.settings(for: nil), rules.global)
    }

    func testOverrideReplacesOnlyTheValuesItSets() {
        var rules = LockRules()
        rules.setRule(LockRule(useTouchID: false), for: slack)
        let settings = rules.settings(for: slack)
        XCTAssertFalse(settings.useTouchID)
        XCTAssertEqual(settings.relockWhenLeaving, rules.global.relockWhenLeaving)
        XCTAssertEqual(settings.fullScreenUnlockDuration, rules.global.fullScreenUnlockDuration)
        XCTAssertEqual(rules.settings(for: mail), rules.global, "Other apps are unaffected")
    }

    func testGlobalChangeReachesAppsThatDontOverrideIt() {
        var rules = LockRules()
        rules.setRule(LockRule(useTouchID: false), for: slack)
        rules.global.fullScreenUnlockDuration = 60
        XCTAssertEqual(rules.settings(for: slack).fullScreenUnlockDuration, 60)
        XCTAssertFalse(rules.settings(for: slack).useTouchID)
    }

    func testOverrideWinsOverGlobal() {
        var rules = LockRules()
        rules.setRule(LockRule(relockWhenLeaving: true), for: slack)
        rules.global.relockWhenLeaving = false
        XCTAssertTrue(rules.settings(for: slack).relockWhenLeaving)
        XCTAssertFalse(rules.settings(for: mail).relockWhenLeaving)
    }

    func testEmptyRuleRemovesTheOverride() {
        var rules = LockRules()
        rules.setRule(LockRule(useTouchID: false), for: slack)
        XCTAssertEqual(rules.overrides.count, 1)
        rules.setRule(.none, for: slack)
        XCTAssertTrue(rules.overrides.isEmpty)
        XCTAssertEqual(rules.rule(for: slack), .none)
    }

    func testEmptyRulesAreDroppedOnCreation() {
        let rules = LockRules(overrides: [slack: .none, mail: LockRule(useTouchID: false)])
        XCTAssertEqual(Array(rules.overrides.keys), [mail])
    }

    // MARK: Saving

    func testRoundTrip() throws {
        var rules = LockRules()
        rules.global.relockWhenLeaving = false
        rules.global.fullScreenUnlockDuration = 900
        rules.setRule(LockRule(fullScreenUnlockDuration: 60, useTouchID: false), for: slack)
        let data = try XCTUnwrap(rules.encoded())
        XCTAssertEqual(LockRules.decoded(from: data), rules)
    }

    func testMissingFieldsTakeStandardValues() throws {
        // As saved by a version that knew fewer settings.
        let json = #"{"version":1,"global":{"relockWhenLeaving":false},"overrides":{"com.apple.mail":{}}}"#
        let rules = try XCTUnwrap(LockRules.decoded(from: Data(json.utf8)))
        XCTAssertFalse(rules.global.relockWhenLeaving)
        XCTAssertEqual(rules.global.fullScreenUnlockDuration, LockSettings.standard.fullScreenUnlockDuration)
        XCTAssertEqual(rules.global.useTouchID, LockSettings.standard.useTouchID)
        XCTAssertTrue(rules.overrides.isEmpty, "Empty saved rules are dropped")
    }

    func testUnknownFieldsAreIgnored() throws {
        // As saved by a newer version.
        let json = #"{"version":1,"global":{"useTouchID":false,"somethingNew":3},"overrides":{},"profiles":[]}"#
        let rules = try XCTUnwrap(LockRules.decoded(from: Data(json.utf8)))
        XCTAssertFalse(rules.global.useTouchID)
    }

    func testEmptyObjectDecodesToStandard() throws {
        let rules = try XCTUnwrap(LockRules.decoded(from: Data("{}".utf8)))
        XCTAssertEqual(rules, LockRules())
    }

    func testUnreadableDataIsRejected() {
        XCTAssertNil(LockRules.decoded(from: Data("not json".utf8)))
        XCTAssertNil(LockRules.decoded(from: Data(#"{"global":{"useTouchID":"yes"}}"#.utf8)))
    }

    // MARK: Migrating from 1.x

    func testMigrationKeepsEverySavedSetting() {
        let rules = LockRules.migrated(relockWhenLeaving: false, fullScreenUnlockDuration: 1800, useTouchID: false)
        XCTAssertEqual(rules.global, LockSettings(relockWhenLeaving: false, fullScreenUnlockDuration: 1800, useTouchID: false))
        XCTAssertTrue(rules.overrides.isEmpty)
        XCTAssertEqual(rules.version, LockRules.currentVersion)
    }

    func testMigrationFillsUnsavedSettingsWithStandardValues() {
        XCTAssertEqual(LockRules.migrated(relockWhenLeaving: nil, fullScreenUnlockDuration: nil, useTouchID: nil), LockRules())
        let partial = LockRules.migrated(relockWhenLeaving: nil, fullScreenUnlockDuration: 60, useTouchID: nil)
        XCTAssertEqual(partial.global.fullScreenUnlockDuration, 60)
        XCTAssertTrue(partial.global.relockWhenLeaving)
        XCTAssertTrue(partial.global.useTouchID)
    }
}
