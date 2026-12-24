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
        static let pinHasLetters = "pinHasLetters"
        static let failedUnlocks = "failedUnlocks"
        static let lockShortcut = "lockShortcut"
        static let lockAllShortcut = "lockAllShortcut"
        static let cardShowsApp = "cardShowsApp"
        static let cardMessage = "cardMessage"
        static let useTouchID = "useTouchID"
        static let relockWhenLeaving = "relockWhenLeaving"
        static let awayLockAfter = "awayLockAfter"
        /// Left by 2.0 development builds (per-app rules); removed on launch.
        static let obsoleteLockRules = "lockRules"
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var pinThrottle = PINAttemptThrottle()

    private(set) var lockedIDs: Set<String>
    /// The same apps in the order they were locked; the first one is the free one.
    private(set) var lockOrder: [String]
    private(set) var hasPIN: Bool
    private(set) var pinLength: Int
    /// The PIN is letters and numbers: the lock card takes letters too.
    private(set) var pinHasLetters: Bool
    /// Wrong PINs, newest first (see `FailedUnlock`).
    private(set) var failedUnlocks: [FailedUnlock]

    /// Offer Touch ID on the lock card. The PIN always works too.
    var useTouchID: Bool {
        didSet { defaults.set(useTouchID, forKey: Key.useTouchID) }
    }

    /// Lock an unlocked app again once it leaves the screen (minimized, hidden,
    /// or all windows closed). Off: it stays unlocked until you're away, the
    /// Mac sleeps or locks, or the app quits.
    var relockWhenLeaving: Bool {
        didSet {
            defaults.set(relockWhenLeaving, forKey: Key.relockWhenLeaving)
            onRelockWhenLeavingChange()
        }
    }
    @ObservationIgnored var onRelockWhenLeavingChange: () -> Void = {}

    /// Lock every unlocked app after this long with no input. 0: never.
    var awayLockAfter: TimeInterval {
        didSet { defaults.set(awayLockAfter, forKey: Key.awayLockAfter) }
    }

    /// The lock card names the app and shows its icon. Off: "This app is locked".
    var cardShowsApp: Bool {
        didSet { defaults.set(cardShowsApp, forKey: Key.cardShowsApp) }
    }

    /// Shown on the lock card instead of "Unlock to open it". Empty: none.
    /// Stored as typed; `LockCard.cleaned` makes it one line when shown.
    var cardMessage: String {
        didSet { defaults.set(cardMessage, forKey: Key.cardMessage) }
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

    /// Locks every protected app and Fortify's own window from anywhere. nil: off.
    var lockAllShortcut: KeyCombo? {
        didSet {
            defaults.set(try? JSONEncoder().encode(lockAllShortcut), forKey: Key.lockAllShortcut)
            onLockAllShortcutChange(lockAllShortcut)
        }
    }
    @ObservationIgnored var onLockAllShortcutChange: (KeyCombo?) -> Void = { _ in }
    var lockAllShortcutRefused = false

    /// Settings is recording a new shortcut: both are let go meanwhile, or
    /// pressing one would lock instead of being recorded.
    @ObservationIgnored var onRecordingShortcut: (Bool) -> Void = { _ in }

    init() {
        let order = defaults.stringArray(forKey: Key.locked) ?? []
        lockOrder = order
        lockedIDs = Set(order)
        hasPIN = defaults.string(forKey: Key.pinHash) != nil
        pinLength = max(4, defaults.integer(forKey: Key.pinLength))
        pinHasLetters = defaults.bool(forKey: Key.pinHasLetters)
        failedUnlocks = defaults.data(forKey: Key.failedUnlocks)
            .flatMap { try? JSONDecoder().decode([FailedUnlock].self, from: $0) } ?? []
        useTouchID = defaults.object(forKey: Key.useTouchID) as? Bool ?? true
        relockWhenLeaving = defaults.object(forKey: Key.relockWhenLeaving) as? Bool ?? true
        awayLockAfter = max(0, defaults.object(forKey: Key.awayLockAfter) as? TimeInterval ?? AwayLock.standard)
        cardShowsApp = defaults.object(forKey: Key.cardShowsApp) as? Bool ?? true
        cardMessage = defaults.string(forKey: Key.cardMessage) ?? ""
        defaults.removeObject(forKey: Key.obsoleteLockRules)
        // Never set: the default. Turned off: stored as JSON null.
        lockShortcut = Self.shortcut(defaults.data(forKey: Key.lockShortcut), default: .lockAppDefault)
        lockAllShortcut = Self.shortcut(defaults.data(forKey: Key.lockAllShortcut), default: .lockAllDefault)
    }

    private static func shortcut(_ data: Data?, default combo: KeyCombo) -> KeyCombo? {
        guard let data else { return combo }
        return try? JSONDecoder().decode(KeyCombo?.self, from: data)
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
        let pin = Passcode.normalized(pin)
        defaults.set(PinHasher.make(pin), forKey: Key.pinHash)
        defaults.removeObject(forKey: Key.pinSalt)
        defaults.set(pin.count, forKey: Key.pinLength)
        defaults.set(Passcode.hasLetters(pin), forKey: Key.pinHasLetters)
        hasPIN = true
        pinLength = pin.count
        pinHasLetters = Passcode.hasLetters(pin)
        pinThrottle.reset()
    }

    /// Checks a typed PIN. `app` names where it was typed, for the attempt log.
    func verify(_ pin: String, app: String) async -> PINVerification {
        let pin = Passcode.normalized(pin)
        let now = ProcessInfo.processInfo.systemUptime
        let remaining = pinThrottle.remainingDelay(at: now)
        if remaining > 0 { return .lockedOut(seconds: Int(ceil(remaining))) }

        guard let stored = defaults.string(forKey: Key.pinHash) else {
            return recordWrongPIN(at: now, app: app)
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

        guard result.0 else { return recordWrongPIN(at: now, app: app) }
        if let upgradedHash = result.1 {
            defaults.set(upgradedHash, forKey: Key.pinHash)
            defaults.removeObject(forKey: Key.pinSalt)
        }
        pinThrottle.reset()
        return .accepted
    }

    private func recordWrongPIN(at uptime: TimeInterval, app: String) -> PINVerification {
        failedUnlocks = FailedUnlock.adding(FailedUnlock(date: Date(), app: app), to: failedUnlocks)
        saveFailedUnlocks()
        lockLog.notice("Wrong PIN for \(app, privacy: .public)")
        guard let delay = pinThrottle.recordFailure(at: uptime) else { return .rejected }
        return .lockedOut(seconds: Int(delay))
    }

    func clearFailedUnlocks() {
        failedUnlocks = []
        saveFailedUnlocks()
    }

    private func saveFailedUnlocks() {
        defaults.set(try? JSONEncoder().encode(failedUnlocks), forKey: Key.failedUnlocks)
    }
}
