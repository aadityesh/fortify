import Foundation
import Observation

enum PINVerification {
    case accepted
    case rejected
    case lockedOut(seconds: Int)
}

/// Persists which apps are locked and the (salted, hashed) PIN.
@MainActor
@Observable
final class LockStore {
    private enum Key {
        static let locked = "lockedBundleIDs"
        static let pinHash = "pinHash"
        static let pinSalt = "pinSalt"
        static let pinLength = "pinLength"
        static let lockRules = "lockRules"
        static let lockShortcut = "lockShortcut"
        /// 1.x kept one key per setting. Read once to fill `lockRules`, then
        /// left in place so going back to 1.x keeps the settings it had.
        static let legacyUseTouchID = "useTouchID"
        static let legacyRelockWhenLeaving = "relockWhenLeaving"
        static let legacyFullScreenUnlockDuration = "fullScreenUnlockDuration"
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var pinThrottle = PINAttemptThrottle()

    private(set) var lockedIDs: Set<String>
    /// The same apps in the order they were locked; the first one is the free one.
    private(set) var lockOrder: [String]
    private(set) var hasPIN: Bool
    private(set) var pinLength: Int

    /// The global lock settings and each app's own changes to them.
    private(set) var rules: LockRules {
        didSet {
            guard rules != oldValue else { return }
            defaults.set(rules.encoded(), forKey: Key.lockRules)
            onRulesChange(oldValue, rules)
        }
    }
    /// Any lock setting changed, global or for one app: (before, after).
    @ObservationIgnored var onRulesChange: (LockRules, LockRules) -> Void = { _, _ in }

    /// The settings in force for an app: the global ones with its own changes applied.
    func settings(for bundleID: String?) -> LockSettings { rules.settings(for: bundleID) }

    func rule(for bundleID: String) -> LockRule { rules.rule(for: bundleID) }

    /// `.none` puts the app back on the global settings.
    func setRule(_ rule: LockRule, for bundleID: String) { rules.setRule(rule, for: bundleID) }

    /// The app has lock options of its own.
    func hasOwnRule(_ bundleID: String) -> Bool { !rules.rule(for: bundleID).isEmpty }

    // Global settings, as Settings and setup show them.

    var useTouchID: Bool {
        get { rules.global.useTouchID }
        set { rules.global.useTouchID = newValue }
    }

    var relockTiming: RelockTiming {
        get { rules.global.relockTiming }
        set { rules.global.relockTiming = newValue }
    }

    var fullScreenUnlockDuration: TimeInterval {
        get { rules.global.fullScreenUnlockDuration }
        set { rules.global.fullScreenUnlockDuration = newValue }
    }

    /// Locks the unlocked app in front from anywhere. nil: off.
    var lockShortcut: KeyCombo? {
        didSet {
            defaults.set(try? JSONEncoder().encode(lockShortcut), forKey: Key.lockShortcut)
            onLockShortcutChange(lockShortcut)
        }
    }
    @ObservationIgnored var onLockShortcutChange: (KeyCombo?) -> Void = { _ in }
    /// macOS refused the shortcut (not saved; it's rechecked on every change).
    var lockShortcutRefused = false
    /// Settings is recording a new shortcut: the current one is let go meanwhile,
    /// or pressing it again would lock instead of being recorded.
    @ObservationIgnored var onRecordingShortcut: (Bool) -> Void = { _ in }

    init() {
        let order = defaults.stringArray(forKey: Key.locked) ?? []
        lockOrder = order
        lockedIDs = Set(order)
        hasPIN = defaults.string(forKey: Key.pinHash) != nil
        pinLength = max(4, defaults.integer(forKey: Key.pinLength))
        if let data = defaults.data(forKey: Key.lockRules), let saved = LockRules.decoded(from: data) {
            rules = saved
        } else {
            // First launch of 2.0 (or unreadable data): start from the 1.x settings.
            let migrated = LockRules.migrated(
                relockWhenLeaving: defaults.object(forKey: Key.legacyRelockWhenLeaving) as? Bool,
                fullScreenUnlockDuration: defaults.object(forKey: Key.legacyFullScreenUnlockDuration) as? TimeInterval,
                useTouchID: defaults.object(forKey: Key.legacyUseTouchID) as? Bool
            )
            rules = migrated
            defaults.set(migrated.encoded(), forKey: Key.lockRules)
        }
        // Never set: the default. Turned off: stored as JSON null.
        if let data = defaults.data(forKey: Key.lockShortcut) {
            lockShortcut = try? JSONDecoder().decode(KeyCombo?.self, from: data)
        } else {
            lockShortcut = .lockAppDefault
        }
    }

    // MARK: Locked apps

    func isLocked(_ bundleID: String) -> Bool { lockedIDs.contains(bundleID) }

    func setLocked(_ bundleID: String, _ locked: Bool) {
        if locked {
            guard lockedIDs.insert(bundleID).inserted else { return }
            lockOrder.append(bundleID)
        } else {
            lockedIDs.remove(bundleID)
            lockOrder.removeAll { $0 == bundleID }
        }
        defaults.set(lockOrder, forKey: Key.locked)
    }

    // MARK: PIN

    func setPIN(_ pin: String) {
        defaults.set(PinHasher.make(pin), forKey: Key.pinHash)
        defaults.removeObject(forKey: Key.pinSalt)
        defaults.set(pin.count, forKey: Key.pinLength)
        hasPIN = true
        pinLength = pin.count
        pinThrottle.reset()
    }

    func verify(_ pin: String) async -> PINVerification {
        let now = ProcessInfo.processInfo.systemUptime
        let remaining = pinThrottle.remainingDelay(at: now)
        if remaining > 0 { return .lockedOut(seconds: Int(ceil(remaining))) }

        guard let stored = defaults.string(forKey: Key.pinHash) else {
            return recordWrongPIN(at: now)
        }
        let salt = defaults.string(forKey: Key.pinSalt).flatMap { Data(base64Encoded: $0) }
        let result = await Task.detached(priority: .userInitiated) {
            if stored.hasPrefix("pbkdf2-sha256$") {
                return (PinHasher.verifies(pin, encoded: stored), nil as String?)
            }
            guard let salt, PinHasher.verifiesLegacy(pin, salt: salt, hexDigest: stored) else {
                return (false, nil)
            }
            // Upgrade old fast hashes on the next successful unlock without
            // running the expensive derivation on the main/event-tap thread.
            return (true, PinHasher.make(pin))
        }.value

        guard result.0 else { return recordWrongPIN(at: now) }
        if let upgradedHash = result.1 {
            defaults.set(upgradedHash, forKey: Key.pinHash)
            defaults.removeObject(forKey: Key.pinSalt)
        }
        pinThrottle.reset()
        return .accepted
    }

    private func recordWrongPIN(at uptime: TimeInterval) -> PINVerification {
        guard let delay = pinThrottle.recordFailure(at: uptime) else { return .rejected }
        return .lockedOut(seconds: Int(delay))
    }
}
