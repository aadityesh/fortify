import AppKit
import Observation
import os
import Sparkle

private let updateLog = Logger(subsystem: "com.aadi.applock", category: "update")

/// Updates through Sparkle.
///
/// Once a day Fortify fetches a small signed file (the appcast) from GitHub
/// Releases. When it lists a newer version, Fortify doesn't interrupt with a
/// window: it shows a notice in the app list, in Settings and in the menu bar
/// menu. **Update** opens Sparkle's window with the notes and Install.
///
/// Safety:
/// - The appcast and the download must both carry an EdDSA signature made with
///   the release key (`SURequireSignedFeed`, `SUPublicEDKey`), checked before
///   anything is unpacked (`SUVerifyUpdateBeforeExtraction`), and the new app
///   must be signed by the same Developer ID.
/// - Nothing installs on its own (`SUAllowsAutomaticUpdates` is off).
/// - Installing quits Fortify, which turns protection off for a moment, so if
///   Fortify is locked by then the restart waits for Touch ID or the PIN.
/// - Without a public key in Info.plist (a build made before the release key
///   was set up) the updater never starts and no update UI shows.
@MainActor
@Observable
final class Updater: NSObject {
    static let shared = Updater()

    /// The newer version found by the last check, like "2.1"; nil when up to date.
    private(set) var availableVersion: String?
    /// "Later" in the app list hides the notice for this version until next launch.
    var noticeDismissed = false
    /// Mirrors Sparkle's setting so SwiftUI redraws when it changes.
    var checksAutomatically = false {
        didSet {
            guard let updater = controller?.updater, updater.automaticallyChecksForUpdates != checksAutomatically else { return }
            updater.automaticallyChecksForUpdates = checksAutomatically
            updateLog.notice("Automatic update checks \(self.checksAutomatically ? "on" : "off", privacy: .public)")
        }
    }
    /// A check asked for from Settings is running.
    private(set) var isChecking = false
    /// When Sparkle last checked, for Settings.
    private(set) var lastCheck: Date?

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private weak var state: AppState?
    /// Install and Relaunch was chosen while Fortify was locked.
    @ObservationIgnored private var pendingRelaunch: (() -> Void)? {
        didSet { installWaiting = pendingRelaunch != nil }
    }
    /// Install and Relaunch is waiting for Touch ID or the PIN; the unlock screen says so.
    private(set) var installWaiting = false

    /// A release key and a feed are in Info.plist.
    static var isConfigured: Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        let key = (info["SUPublicEDKey"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let feed = info["SUFeedURL"] as? String ?? ""
        // HTTPS, or this Mac itself (for testing a release before it's published).
        return !key.isEmpty && (feed.hasPrefix("https://") || feed.hasPrefix("http://127.0.0.1:"))
    }

    var isAvailable: Bool { controller != nil }

    /// Show the notice in the app list.
    var showsNotice: Bool { availableVersion != nil && !noticeDismissed }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func start(state: AppState) {
        self.state = state
        guard controller == nil else { return }
        guard Self.isConfigured else {
            updateLog.notice("Updates off: no release key in Info.plist")
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        self.controller = controller
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
        lastCheck = controller.updater.lastUpdateCheckDate
        updateLog.notice("Updater started; automatic checks \(self.checksAutomatically ? "on" : "off", privacy: .public)")
    }

    /// Opens Sparkle's window: the found update with its notes and Install, or
    /// "You're up to date". Asked for by the user, so it always shows.
    func checkForUpdates() {
        guard let controller else { return }
        isChecking = true
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// Called after Touch ID or the PIN, in case an install is waiting on it.
    func didUnlock() {
        guard let relaunch = pendingRelaunch else { return }
        pendingRelaunch = nil
        updateLog.notice("Unlocked; installing the update")
        state?.allowQuit = true
        relaunch()
    }

    private func found(_ item: SUAppcastItem) {
        let version = item.displayVersionString
        if version != availableVersion { noticeDismissed = false }
        availableVersion = version
        updateLog.notice("Update available: \(version, privacy: .public)")
    }

    private func finishedCheck() {
        isChecking = false
        lastCheck = controller?.updater.lastUpdateCheckDate ?? Date()
    }
}

// MARK: - SPUUpdaterDelegate

extension Updater: SPUUpdaterDelegate {
    nonisolated func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool {
        // The switch is in Settings → General; no extra pop-up on second launch.
        false
    }

    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        MainActor.assumeIsolated { found(item) }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        MainActor.assumeIsolated { availableVersion = nil }
    }

    nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        MainActor.assumeIsolated {
            finishedCheck()
            if let error = error as NSError?, error.domain == SUSparkleErrorDomain,
               error.code != Int(SUError.noUpdateError.rawValue) {
                updateLog.error("Update check ended: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    nonisolated func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState) {
        MainActor.assumeIsolated {
            // Skip This Version: Sparkle won't offer it again, so neither do we.
            if choice == .skip { availableVersion = nil }
        }
    }

    nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated {
            let unlocked = state?.phase == .unlocked || state?.phase == .permissions
            guard let state, state.store.hasPIN, !unlocked else {
                self.state?.allowQuit = true
                return false
            }
            // Installing quits Fortify, which turns protection off for a
            // moment. Someone who isn't you mustn't be able to start that.
            updateLog.notice("Install waits for unlock")
            pendingRelaunch = installHandler
            state.quitAfterUnlock = false
            NotificationCenter.default.post(name: .fortifyShowMainWindow, object: nil)
            return true
        }
    }

    nonisolated func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        MainActor.assumeIsolated {
            updateLog.notice("Relaunching into the update")
            state?.allowQuit = true
        }
    }
}

// MARK: - SPUStandardUserDriverDelegate

extension Updater: SPUStandardUserDriverDelegate {
    /// Fortify runs in the background most of the time, so scheduled checks
    /// that find an update show Fortify's own notice instead of a window.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        MainActor.assumeIsolated { found(update) }
    }
}

extension Notification.Name {
    /// Bring the main window forward (to unlock), from code that can't see AppDelegate.
    static let fortifyShowMainWindow = Notification.Name("com.aadi.applock.showMainWindow")
}
