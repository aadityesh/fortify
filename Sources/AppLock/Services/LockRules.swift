import Foundation

/// The lock settings that apply to one app, with nothing left unset.
struct LockSettings: Codable, Equatable, Sendable {
    /// Relock an unlocked app once it leaves the screen (minimized, hidden, or
    /// all windows closed). Off: it stays unlocked until sleep, screen lock or quit.
    var relockWhenLeaving: Bool
    /// How long a full-screen app may stay unlocked after it is parked on
    /// another Space. The timer starts when the app leaves the active Space.
    var fullScreenUnlockDuration: TimeInterval
    /// Offer Touch ID on the lock card. The PIN always works too.
    var useTouchID: Bool

    /// What a new install starts with.
    static let standard = LockSettings(
        relockWhenLeaving: true,
        fullScreenUnlockDuration: 300,
        useTouchID: true
    )

    init(relockWhenLeaving: Bool, fullScreenUnlockDuration: TimeInterval, useTouchID: Bool) {
        self.relockWhenLeaving = relockWhenLeaving
        self.fullScreenUnlockDuration = fullScreenUnlockDuration
        self.useTouchID = useTouchID
    }

    /// Fields added in later versions are missing from settings saved by
    /// earlier ones: they take the standard value instead of failing to load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let standard = Self.standard
        relockWhenLeaving = try c.decodeIfPresent(Bool.self, forKey: .relockWhenLeaving) ?? standard.relockWhenLeaving
        fullScreenUnlockDuration = try c.decodeIfPresent(TimeInterval.self, forKey: .fullScreenUnlockDuration)
            ?? standard.fullScreenUnlockDuration
        useTouchID = try c.decodeIfPresent(Bool.self, forKey: .useTouchID) ?? standard.useTouchID
    }

    /// These settings with every value the rule sets put in place.
    func applying(_ rule: LockRule) -> LockSettings {
        var result = self
        if let value = rule.relockWhenLeaving { result.relockWhenLeaving = value }
        if let value = rule.fullScreenUnlockDuration { result.fullScreenUnlockDuration = value }
        if let value = rule.useTouchID { result.useTouchID = value }
        return result
    }
}

/// One app's changes to the global settings. A nil value follows the global one,
/// so changing a global setting still reaches every app that hasn't set its own.
struct LockRule: Codable, Equatable, Sendable {
    var relockWhenLeaving: Bool?
    var fullScreenUnlockDuration: TimeInterval?
    var useTouchID: Bool?

    static let none = LockRule()

    var isEmpty: Bool { self == .none }
}

/// Every lock setting: the global ones, and each app's own changes to them.
/// Saved as one JSON value, so it can grow (profiles, schedules) without a
/// new preference key per setting.
struct LockRules: Codable, Equatable, Sendable {
    /// Bumped when the saved shape changes in a way decoding can't absorb.
    static let currentVersion = 1

    var version = LockRules.currentVersion
    var global = LockSettings.standard
    /// Keyed by bundle ID. Never holds an empty rule.
    private(set) var overrides: [String: LockRule] = [:]

    init(global: LockSettings = .standard, overrides: [String: LockRule] = [:]) {
        self.global = global
        self.overrides = overrides.filter { !$0.value.isEmpty }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        global = try c.decodeIfPresent(LockSettings.self, forKey: .global) ?? .standard
        overrides = (try c.decodeIfPresent([String: LockRule].self, forKey: .overrides) ?? [:])
            .filter { !$0.value.isEmpty }
    }

    /// The settings in force for an app. nil (an app without a bundle ID): the global ones.
    func settings(for bundleID: String?) -> LockSettings {
        guard let bundleID, let rule = overrides[bundleID] else { return global }
        return global.applying(rule)
    }

    /// The app's own changes; `.none` when it follows the global settings.
    func rule(for bundleID: String) -> LockRule {
        overrides[bundleID] ?? .none
    }

    /// An empty rule removes the app's entry: it follows the global settings again.
    mutating func setRule(_ rule: LockRule, for bundleID: String) {
        overrides[bundleID] = rule.isEmpty ? nil : rule
    }

    // MARK: - Saving

    func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(self)
    }

    /// nil when the data can't be read; the caller falls back to `migrated`.
    static func decoded(from data: Data) -> LockRules? {
        try? JSONDecoder().decode(LockRules.self, from: data)
    }

    /// Settings saved by 1.x, one preference key each. A missing value (never
    /// changed) takes the standard one, as 1.x did.
    static func migrated(
        relockWhenLeaving: Bool?,
        fullScreenUnlockDuration: TimeInterval?,
        useTouchID: Bool?
    ) -> LockRules {
        LockRules(global: LockSettings.standard.applying(LockRule(
            relockWhenLeaving: relockWhenLeaving,
            fullScreenUnlockDuration: fullScreenUnlockDuration,
            useTouchID: useTouchID
        )))
    }
}
