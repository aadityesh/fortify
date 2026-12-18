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
    // MARK: Relock timing (step 2)

    func testRelockTimingMapsToStoredFields() {
        var settings = LockSettings.standard
        XCTAssertEqual(settings.relockTiming, .immediately)
        settings.relockTiming = .after(300)
        XCTAssertTrue(settings.relockWhenLeaving)
        XCTAssertEqual(settings.relockDelay, 300)
        settings.relockTiming = .onSleepOrLock
        XCTAssertFalse(settings.relockWhenLeaving)
        XCTAssertEqual(settings.relockDelay, 0)
        XCTAssertEqual(RelockTiming(relockWhenLeaving: true, delay: 0), .immediately)
        XCTAssertEqual(RelockTiming(relockWhenLeaving: false, delay: 60), .onSleepOrLock)
    }

    func testAppRelockTimingSetsAndClearsBothFields() {
        var rule = LockRule()
        XCTAssertNil(rule.relockTiming)
        rule.relockTiming = .after(60)
        XCTAssertEqual(rule.relockWhenLeaving, true)
        XCTAssertEqual(rule.relockDelay, 60)
        rule.relockTiming = nil
        XCTAssertTrue(rule.isEmpty)
    }

    func testAppRelockTimingIgnoresGlobalDelay() {
        // An app set to "Right away" must not pick up a global delay.
        var rules = LockRules()
        rules.global.relockTiming = .after(900)
        var rule = LockRule()
        rule.relockTiming = .immediately
        rules.setRule(rule, for: slack)
        XCTAssertEqual(rules.settings(for: slack).relockTiming, .immediately)
        XCTAssertEqual(rules.settings(for: mail).relockTiming, .after(900))
    }

    func testUnlockMethodMapsToTouchID() {
        var rule = LockRule()
        XCTAssertNil(rule.unlockMethod)
        rule.unlockMethod = .pinOnly
        XCTAssertEqual(rule.useTouchID, false)
        var rules = LockRules()
        rules.setRule(rule, for: slack)
        XCTAssertEqual(rules.settings(for: slack).unlockMethod, .pinOnly)
        XCTAssertEqual(rules.settings(for: mail).unlockMethod, .touchIDOrPIN)
        rule.unlockMethod = nil
        XCTAssertTrue(rule.isEmpty)
    }

    func testStep1DataHasNoRelockDelay() throws {
        let json = #"{"version":1,"global":{"relockWhenLeaving":true,"fullScreenUnlockDuration":300,"useTouchID":true},"overrides":{}}"#
        let rules = try XCTUnwrap(LockRules.decoded(from: Data(json.utf8)))
        XCTAssertEqual(rules.global.relockTiming, .immediately)
    }

    func testNegativeRelockDelayIsTreatedAsNone() throws {
        let json = #"{"global":{"relockDelay":-5},"overrides":{"com.apple.mail":{"relockWhenLeaving":true,"relockDelay":-1}}}"#
        let rules = try XCTUnwrap(LockRules.decoded(from: Data(json.utf8)))
        XCTAssertEqual(rules.global.relockDelay, 0)
        XCTAssertEqual(rules.settings(for: mail).relockTiming, .immediately)
    }

    func testRelockChoicesKeepAnUnlistedDelayInOrder() {
        XCTAssertEqual(RelockTiming.choices(including: .after(300)), RelockTiming.choices)
        XCTAssertEqual(RelockTiming.choices(including: .onSleepOrLock), RelockTiming.choices)
        let withTwoMinutes = RelockTiming.choices(including: .after(120))
        XCTAssertEqual(withTwoMinutes.count, RelockTiming.choices.count + 1)
        XCTAssertEqual(withTwoMinutes.firstIndex(of: .after(120)), withTwoMinutes.firstIndex(of: .after(300))! - 1)
        let withTwoHours = RelockTiming.choices(including: .after(7200))
        XCTAssertEqual(withTwoHours.last, .onSleepOrLock)
        XCTAssertEqual(withTwoHours.dropLast().last, .after(7200))
    }

    func testDurationText() {
        XCTAssertEqual(DurationText.text(30), "30 seconds")
        XCTAssertEqual(DurationText.text(60), "1 minute")
        XCTAssertEqual(DurationText.text(900), "15 minutes")
        XCTAssertEqual(DurationText.text(3600), "1 hour")
        XCTAssertEqual(DurationText.text(7200), "2 hours")
        XCTAssertEqual(DurationText.text(5400), "90 minutes")
        XCTAssertEqual(RelockTiming.after(300).title, "After 5 minutes")
        XCTAssertEqual(DurationText.choices([60, 300], including: 120), [60, 120, 300])
        XCTAssertEqual(DurationText.choices([60, 300], including: 300), [60, 300])
    }
}
