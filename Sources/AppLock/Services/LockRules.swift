import Foundation

/// The lock settings that apply to one app, with nothing left unset.
struct LockSettings: Codable, Equatable, Sendable {
    /// Relock an unlocked app once it leaves the screen (minimized, hidden, or
    /// all windows closed). Off: it stays unlocked until sleep, screen lock or quit.
    var relockWhenLeaving: Bool
    /// With `relockWhenLeaving`: how long after leaving the screen the app
    /// relocks. 0: right away. Coming back to it first keeps it unlocked.
    var relockDelay: TimeInterval
    /// How long a full-screen app may stay unlocked after it is parked on
    /// another Space. The timer starts when the app leaves the active Space.
    var fullScreenUnlockDuration: TimeInterval
    /// Offer Touch ID on the lock card. The PIN always works too.
    var useTouchID: Bool

    /// What a new install starts with.
    static let standard = LockSettings(
        relockWhenLeaving: true,
        relockDelay: 0,
        fullScreenUnlockDuration: 300,
        useTouchID: true
    )

    /// The full-screen times offered in Settings and lock options.
    static let fullScreenDurations: [TimeInterval] = [60, 300, 600, 900, 1800]

    init(
        relockWhenLeaving: Bool,
        relockDelay: TimeInterval = 0,
        fullScreenUnlockDuration: TimeInterval,
        useTouchID: Bool
    ) {
        self.relockWhenLeaving = relockWhenLeaving
        self.relockDelay = max(0, relockDelay)
        self.fullScreenUnlockDuration = fullScreenUnlockDuration
        self.useTouchID = useTouchID
    }

    /// Fields added in later versions are missing from settings saved by
    /// earlier ones: they take the standard value instead of failing to load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let standard = Self.standard
        relockWhenLeaving = try c.decodeIfPresent(Bool.self, forKey: .relockWhenLeaving) ?? standard.relockWhenLeaving
        relockDelay = max(0, try c.decodeIfPresent(TimeInterval.self, forKey: .relockDelay) ?? standard.relockDelay)
        fullScreenUnlockDuration = try c.decodeIfPresent(TimeInterval.self, forKey: .fullScreenUnlockDuration)
            ?? standard.fullScreenUnlockDuration
        useTouchID = try c.decodeIfPresent(Bool.self, forKey: .useTouchID) ?? standard.useTouchID
    }

    /// These settings with every value the rule sets put in place.
    func applying(_ rule: LockRule) -> LockSettings {
        var result = self
        if let value = rule.relockWhenLeaving { result.relockWhenLeaving = value }
        if let value = rule.relockDelay { result.relockDelay = max(0, value) }
        if let value = rule.fullScreenUnlockDuration { result.fullScreenUnlockDuration = value }
        if let value = rule.useTouchID { result.useTouchID = value }
        return result
    }

    /// `relockWhenLeaving` and `relockDelay` as the one choice the user makes.
    var relockTiming: RelockTiming {
        get { RelockTiming(relockWhenLeaving: relockWhenLeaving, delay: relockDelay) }
        set {
            relockWhenLeaving = newValue.relockWhenLeaving
            relockDelay = newValue.delay
        }
    }

    var unlockMethod: UnlockMethod {
        get { useTouchID ? .touchIDOrPIN : .pinOnly }
        set { useTouchID = newValue.useTouchID }
    }
}

/// One app's changes to the global settings. A nil value follows the global one,
/// so changing a global setting still reaches every app that hasn't set its own.
struct LockRule: Codable, Equatable, Sendable {
    var relockWhenLeaving: Bool?
    var relockDelay: TimeInterval?
    var fullScreenUnlockDuration: TimeInterval?
    var useTouchID: Bool?

    static let none = LockRule()

    var isEmpty: Bool { self == .none }

    /// nil: follows the global relock timing. Set together, so the app never
    /// mixes its own relock choice with the global delay.
    var relockTiming: RelockTiming? {
        get { relockWhenLeaving.map { RelockTiming(relockWhenLeaving: $0, delay: relockDelay ?? 0) } }
        set {
            relockWhenLeaving = newValue?.relockWhenLeaving
            relockDelay = newValue?.delay
        }
    }

    /// nil: follows the global Touch ID setting.
    var unlockMethod: UnlockMethod? {
        get { useTouchID.map { $0 ? .touchIDOrPIN : .pinOnly } }
        set { useTouchID = newValue?.useTouchID }
    }
}

/// When an unlocked app locks again after it leaves the screen (minimized,
/// hidden, or every window closed). Sleep, screen lock and "Lock all" always relock.
enum RelockTiming: Hashable, Sendable {
    case immediately
    /// Coming back to the app before this time is up keeps it unlocked.
    case after(TimeInterval)
    /// Leaving the app doesn't relock it.
    case onSleepOrLock

    init(relockWhenLeaving: Bool, delay: TimeInterval) {
        if !relockWhenLeaving {
            self = .onSleepOrLock
        } else if delay > 0 {
            self = .after(delay)
        } else {
            self = .immediately
        }
    }

    var relockWhenLeaving: Bool { self != .onSleepOrLock }

    var delay: TimeInterval {
        if case .after(let seconds) = self { seconds } else { 0 }
    }

    static let choices: [RelockTiming] = [.immediately, .after(60), .after(300), .after(900), .after(3600), .onSleepOrLock]

    /// The choices, with `current` added in order if it isn't one of them.
    static func choices(including current: RelockTiming) -> [RelockTiming] {
        guard !choices.contains(current), case .after(let seconds) = current else { return choices }
        var result = choices
        let index = result.firstIndex { $0 == .onSleepOrLock || $0.delay > seconds } ?? result.endIndex
        result.insert(current, at: index)
        return result
    }

    var title: String {
        switch self {
        case .immediately: "Right away"
        case .after(let seconds): "After \(DurationText.text(seconds))"
        case .onSleepOrLock: "Only when my Mac sleeps or locks"
        }
    }
}

/// How an app's lock card can be unlocked.
enum UnlockMethod: CaseIterable, Hashable, Sendable {
    case touchIDOrPIN
    case pinOnly

    var useTouchID: Bool { self == .touchIDOrPIN }

    var title: String {
        switch self {
        case .touchIDOrPIN: "Touch ID or PIN"
        case .pinOnly: "PIN only"
        }
    }
}

enum DurationText {
    /// "30 seconds", "1 minute", "15 minutes", "1 hour", "2 hours".
    static func text(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return s == 1 ? "1 second" : "\(s) seconds" }
        if s < 3600 || s % 3600 != 0 {
            let m = s / 60
            return m == 1 ? "1 minute" : "\(m) minutes"
        }
        let h = s / 3600
        return h == 1 ? "1 hour" : "\(h) hours"
    }

    /// The durations, with `current` added in order if it isn't one of them.
    static func choices(_ durations: [TimeInterval], including current: TimeInterval) -> [TimeInterval] {
        durations.contains(current) ? durations : (durations + [current]).sorted()
    }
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
