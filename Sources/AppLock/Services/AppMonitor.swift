import AppKit

/// Decides which apps are locked right now and asks for the PIN when one is opened.
///
/// Two independent layers:
/// - `LockGuard` keeps every locked app hidden until it's unlocked. That's the lock.
///   Opening one puts up its shield over every display first, so the app is never seen.
/// - The notch card asks for the PIN when the user tries to open one. It never
///   captures input, so if it fails ⌘Tab still gets the user out.
@MainActor
final class AppMonitor {
    private let store: LockStore
    private let notch = NotchPanelController()
    private let presence = PresenceWatcher()
    private let lockGuard = LockGuard()
    private var sessionUnlocked: Set<String> = []
    /// The app the user was in before opening a locked one; Esc goes back there.
    private var previousApp: NSRunningApplication?
    /// Apps the user was in, most recent first; the lock shortcut goes back to
    /// the one before the app it locks.
    private var recentApps: [NSRunningApplication] = []
    private let lockShortcut = GlobalHotKey(id: 1, name: "lock")
    private let lockAllShortcut = GlobalHotKey(id: 2, name: "lock all")
    private lazy var notifier = LockNotifier()
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    /// Polls how long the Mac has had no input, for the away lock.
    private var idleTimer: Timer?
    /// The away time has passed in this idle stretch; reset on input.
    private var awayHandled = false
    /// When a call (camera or microphone in use) was last seen while the Mac
    /// had no input; the away time counts from here too.
    private var lastCallSeen: Date?
    /// A call is holding off the away lock; logged when this changes.
    private var holdingForCall = false
    /// Sleep or screen lock: AppLock's own window should lock too.
    var onSessionLocked: () -> Void = {}
    /// Away from the Mac for the away time: AppLock's own window locks too.
    var onAway: () -> Void = {}
    /// The Lock All shortcut: AppLock's own window locks too.
    var onLockAll: () -> Void = {}
    /// Just before a card appears (e.g. to put away our own window on another Space,
    /// so activating Fortify doesn't switch Spaces to it).
    var onWillPresentCard: () -> Void = {}

    init(store: LockStore) {
        self.store = store
    }

    func start() {
        store.onRelockWhenLeavingChange = { [weak self] in self?.relockWhenLeavingChanged() }
        let idleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAway() }
        }
        idleTimer.tolerance = 1
        self.idleTimer = idleTimer
        // Leaving the screen (minimize, ⌘H, closing every window) relocks the app.
        presence.onLeftScreen = { [weak self] app, reason in
            self?.appLeftScreen(app, reason: reason)
        }

        lockGuard.lockedIDs = { [weak self] in self?.store.lockedIDs ?? [] }
        lockGuard.guardedIDs = { [weak self] in self?.mustStayHidden() ?? [] }
        lockGuard.showsApp = { [weak self] in self?.store.cardShowsApp ?? true }
        lockGuard.onAttempt = { [weak self] app in self?.challenge(app, freshLaunch: false) }
        lockGuard.start()

        lockShortcut.onPress = { [weak self] in self?.lockFrontmost() }
        registerLockShortcut(store.lockShortcut)
        store.onLockShortcutChange = { [weak self] combo in self?.registerLockShortcut(combo) }
        lockAllShortcut.onPress = { [weak self] in
            guard let self else { return }
            lockLog.notice("Lock All shortcut")
            Telemetry.shared.count(.lockAllShortcut)
            self.relockAll()
            self.onLockAll()
        }
        registerLockAllShortcut(store.lockAllShortcut)
        store.onLockAllShortcutChange = { [weak self] combo in self?.registerLockAllShortcut(combo) }
        store.onRecordingShortcut = { [weak self] recording in
            guard let self else { return }
            if recording {
                self.lockShortcut.unregister()
                self.lockAllShortcut.unregister()
            } else {
                self.registerLockShortcut(self.store.lockShortcut)
                self.registerLockAllShortcut(self.store.lockAllShortcut)
            }
        }
        if let front = NSWorkspace.shared.frontmostApplication { noteRecent(front) }

        let ws = NSWorkspace.shared.notificationCenter
        // Before the app has drawn anything: cover the screen so its first
        // window never shows. The card follows once it has launched.
        observe(ws, NSWorkspace.willLaunchApplicationNotification) { [weak self] app in
            guard let self, let id = app.bundleIdentifier, self.mustStayHidden().contains(id) else { return }
            self.lockGuard.raiseShield(for: app)
        }
        observe(ws, NSWorkspace.didLaunchApplicationNotification) { [weak self] app in
            self?.challenge(app, freshLaunch: true)
        }
        observe(ws, NSWorkspace.didActivateApplicationNotification) { [weak self] app in
            self?.challenge(app, freshLaunch: false)
            self?.notePrevious(app)
            self?.noteRecent(app)
        }
        // Selecting a full-screen Space can change the frontmost app without a
        // useful activation notification. Recheck the app on the active Space.
        observeEvent(ws, NSWorkspace.activeSpaceDidChangeNotification) { [weak self] _ in
            self?.challengeFrontmost()
        }
        // Reopening a closed-window app may unhide the existing process without
        // activating it (it can still be the frontmost process).
        observe(ws, NSWorkspace.didUnhideApplicationNotification) { [weak self] app in
            self?.challenge(app, freshLaunch: false)
        }
        observe(ws, NSWorkspace.didTerminateApplicationNotification) { [weak self] app in
            self?.appTerminated(app)
        }
        // ⌘H: relock straight away instead of waiting for the presence check.
        observe(ws, NSWorkspace.didHideApplicationNotification) { [weak self] app in
            self?.appLeftScreen(app, reason: "hidden")
        }

        // Re-lock everything when the Mac sleeps or the screen locks.
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observeEvent(ws, name) { [weak self] _ in self?.sessionLocked() }
        }
        observeEvent(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) { [weak self] _ in
            self?.sessionLocked()
        }
        // A locked app that was frontmost when the screen locked gets challenged again.
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observeEvent(ws, name) { [weak self] _ in self?.challengeFrontmost() }
        }
        observeEvent(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) { [weak self] _ in
            self?.challengeFrontmost()
        }
    }

    /// Turned on: unlocked apps already off screen relock now (the watcher
    /// reports them again). Turned off: nothing to do until they leave.
    private func relockWhenLeavingChanged() {
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, sessionUnlocked.contains(id) else { continue }
            presence.watch(app)
        }
    }

    // MARK: - Relocking after leaving

    /// An unlocked app left the screen: relock it, unless "Lock when I leave
    /// an app" is off.
    private func appLeftScreen(_ app: NSRunningApplication, reason: String) {
        guard let id = app.bundleIdentifier, sessionUnlocked.contains(id) else { return }
        guard store.relockWhenLeaving else {
            lockLog.notice("\(id, privacy: .public) left the screen (\(reason, privacy: .public)); stays unlocked (lock when leaving is off)")
            return
        }
        relock(app, because: "left the screen (\(reason))")
    }

    /// Locks an unlocked app again and hides it; opening it asks again.
    private func relock(_ app: NSRunningApplication, because reason: String) {
        guard let id = app.bundleIdentifier, sessionUnlocked.remove(id) != nil else { return }
        presence.stop(app)
        lockLog.notice("Relocked \(id, privacy: .public): \(reason, privacy: .public)")
        // A process with no windows can remain frontmost; hiding it makes
        // reopening it observable (didUnhide) and the guard keeps it so.
        // Already hidden (⌘H): nothing to do.
        if !app.isHidden { lockGuard.enforce(app) }
    }

    // MARK: - Away from the Mac

    /// Every 5s: once the Mac has had no input for the away time, every
    /// unlocked app locks, and so does Fortify's own window. Once per idle stretch.
    /// A call (camera or microphone in use) counts as being there: nobody
    /// touches the keyboard on a video call.
    private func checkAway() {
        let idle = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: CGEventType(rawValue: ~0)!
        )
        let threshold = store.awayLockAfter
        // Only asked once input alone would lock, so calls cost nothing otherwise.
        if AwayLock.isDue(idleSeconds: idle, after: threshold) {
            let onCall = CallDetector.isCallInProgress()
            if onCall { lastCallSeen = Date() }
            if onCall != holdingForCall {
                holdingForCall = onCall
                if onCall {
                    lockLog.notice("No input for \(Int(idle))s, but a camera or microphone is in use: not locking during the call")
                } else {
                    lockLog.notice("The call ended; locking if there's still no input after the away time")
                }
            }
        }
        let away = AwayLock.awaySeconds(
            sinceInput: idle, sinceCall: lastCallSeen.map { Date().timeIntervalSince($0) }
        )
        guard AwayLock.isDue(idleSeconds: away, after: threshold) else {
            awayHandled = false
            return
        }
        guard !awayHandled else { return }
        awayHandled = true
        lockLog.notice("Away from the Mac for \(Int(away))s: locking every app")
        lockEveryUnlockedApp(because: "away from the Mac")
        onAway()
    }

    private func sessionLocked() {
        sessionUnlocked.removeAll()
        presence.stopAll()
        notch.dismiss(result: .abandoned)
        lockGuard.tick()
        onSessionLocked()
    }

    /// "Lock all apps now": every locked app hides and asks again next time it's opened.
    func relockAll() {
        lockEveryUnlockedApp(because: "Lock All")
    }

    /// Lock All and the away lock. Like the screen locking: every unlocked app
    /// hides and nothing asks for the PIN until one is opened again. The app
    /// in front goes as with the lock shortcut (no card, the user is taken
    /// back to the app before it); asking for it straight away would put a
    /// card up that nobody asked for.
    private func lockEveryUnlockedApp(because reason: String) {
        let front = NSWorkspace.shared.frontmostApplication
        for app in unlockedApps where app.processIdentifier != front?.processIdentifier {
            relock(app, because: reason)
        }
        if let front, let id = front.bundleIdentifier, sessionUnlocked.contains(id), store.isLocked(id) {
            lockInFront(front, because: reason)
        }
        sessionUnlocked.removeAll()
        presence.stopAll()
        lockGuard.tick()
    }

    // MARK: - Lock shortcut

    private func registerLockShortcut(_ combo: KeyCombo?) {
        store.lockShortcutRefused = !lockShortcut.register(combo)
    }

    private func registerLockAllShortcut(_ combo: KeyCombo?) {
        store.lockAllShortcutRefused = !lockAllShortcut.register(combo)
    }

    /// The lock shortcut: the unlocked app in front locks at once, and the user
    /// is back in the app they were in before it. Anything else just beeps.
    private func lockFrontmost() {
        guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
              sessionUnlocked.contains(id), store.isLocked(id) else {
            NSSound.beep()
            return
        }
        lockInFront(app, because: "lock shortcut")
        Telemetry.shared.count(.lockShortcut)
        notifier.appLocked(app)
    }

    /// Protected apps unlocked right now, by name (the menu bar lists them).
    var unlockedApps: [NSRunningApplication] {
        var seen: Set<String> = []
        return NSWorkspace.shared.runningApplications
            .filter { app in
                guard let id = app.bundleIdentifier, !app.isTerminated,
                      sessionUnlocked.contains(id), store.isLocked(id) else { return false }
                return seen.insert(id).inserted
            }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    /// Locks one unlocked app now (from the menu bar). In front, it goes as
    /// with the lock shortcut; otherwise it's hidden.
    func lock(_ app: NSRunningApplication) {
        guard let id = app.bundleIdentifier, sessionUnlocked.contains(id) else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
            lockInFront(app, because: "menu bar")
        } else {
            relock(app, because: "menu bar")
        }
    }

    /// Locks the app in front and takes the user back to the one before it.
    private func lockInFront(_ app: NSRunningApplication, because reason: String) {
        guard let id = app.bundleIdentifier, sessionUnlocked.remove(id) != nil else { return }
        presence.stop(app)
        lockLog.notice("Relocked \(id, privacy: .public): \(reason, privacy: .public)")
        // Chosen before hiding: macOS would otherwise pick whichever app is next.
        let guarded = mustStayHidden()
        let back = recentApps.first {
            $0.processIdentifier != app.processIdentifier && !$0.isTerminated && !$0.isHidden
                && !guarded.contains($0.bundleIdentifier ?? "")
        } ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        if let back {
            DispatchQueue.global(qos: .userInteractive).async { AppHider.activate(back) }
        }
        lockGuard.lockNow(app)
    }

    /// Ordinary apps (Dock icon), not Fortify itself.
    private func noteRecent(_ app: NSRunningApplication) {
        guard app.activationPolicy == .regular,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        recentApps.removeAll { $0.processIdentifier == app.processIdentifier || $0.isTerminated }
        recentApps.insert(app, at: 0)
        if recentApps.count > 8 { recentApps.removeLast() }
    }

    // MARK: - Locking

    /// Apps that are locked and not unlocked this session.
    private func mustStayHidden() -> Set<String> {
        let me = Bundle.main.bundleIdentifier
        return Set(store.lockOrder.filter { $0 != me && !sessionUnlocked.contains($0) })
    }

    private func challenge(_ app: NSRunningApplication, freshLaunch: Bool) {
        guard let id = app.bundleIdentifier,
              id != Bundle.main.bundleIdentifier,
              store.isLocked(id), !app.isTerminated else { return }
        if sessionUnlocked.contains(id) {
            // Its watcher may have stopped after it left the screen while
            // "Lock when I leave an app" was off: watch it again.
            presence.watch(app)
            return
        }
        // First, before anything slower: macOS is showing the app right now.
        lockGuard.raiseShield(for: app)
        // macOS often reports a new app active before it reports the launch.
        let freshLaunch = freshLaunch || app.launchDate.map { Date().timeIntervalSince($0) < 5 } ?? false

        if notch.currentApp?.processIdentifier == app.processIdentifier {
            notch.refocus()
            return
        }
        // Covered where it is while the card is up, rather than hidden: hiding
        // makes macOS jump to another Space, or leaves an empty one.
        lockGuard.cardOpened(for: app)
        // The newest app the user tried to open gets the card; any other locked
        // app simply stays hidden until it's opened again.
        present(app, freshLaunch: freshLaunch)
    }

    /// Settings → Lock Card → Preview: the real card, in the notch, as it
    /// opens over a locked app, with today's settings and a sample app. Nothing
    /// is locked or shielded: esc, or any PIN, puts it away. A real card is
    /// never replaced by a preview, but replaces one.
    func previewCard() {
        guard !notch.isPresenting else { return }
        let store = store
        let note = LockCard.cleaned(store.cardMessage)
        let sample = "/System/Applications/Calendar.app"
        notch.present(
            app: .current,
            appName: "Calendar",
            appIcon: NSWorkspace.shared.icon(forFile: sample),
            pinLength: store.pinLength,
            pinHasLetters: store.pinHasLetters,
            useTouchID: store.useTouchID,
            showsApp: store.cardShowsApp,
            note: note.isEmpty ? nil : note,
            background: store.cardBackground,
            backgroundImage: store.cardBackgroundImage,
            cardSize: store.cardSize,
            isPreview: true,
            // Any PIN closes it: nothing is checked, so it can't be used to guess the PIN.
            verify: { _ in .accepted },
            setPIN: { store.setPIN($0) },
            completion: { _ in },
            dismissed: { _ in }
        )
    }

    private func present(_ app: NSRunningApplication, freshLaunch: Bool) {
        onWillPresentCard()
        let store = store
        let note = LockCard.cleaned(store.cardMessage)
        let name = app.localizedName ?? app.bundleIdentifier ?? "An app"
        notch.present(
            app: app,
            pinLength: store.pinLength,
            pinHasLetters: store.pinHasLetters,
            useTouchID: store.useTouchID,
            showsApp: store.cardShowsApp,
            note: note.isEmpty ? nil : note,
            background: store.cardBackground,
            backgroundImage: store.cardBackgroundImage,
            cardSize: store.cardSize,
            verify: { await store.verify($0, app: name) },
            setPIN: { store.setPIN($0) },
            completion: { [weak self] result in
                guard let self else { return }
                switch result {
                case .unlocked:
                    // Unlock before showing, so the guard lets it be.
                    if let id = app.bundleIdentifier { self.sessionUnlocked.insert(id) }
                    self.lockGuard.cardUnlocked(for: app)
                    AppHider.unhide(app)
                    // Opened from the Dock while minimized: show the window, no second click.
                    AppHider.restoreMinimizedWindow(app)
                    app.activate(options: [.activateAllWindows])
                    self.showAfterUnlock(app)
                    self.presence.watch(app)
                case .cancelled:
                    // The user doesn't want it any more: a fresh launch is
                    // closed, an already-running app just stays hidden.
                    // Either way the guard lets go of the card, so the shield
                    // can't wait on an app that ignores the quit (unsaved work).
                    if freshLaunch { app.terminate() }
                    self.lockGuard.cardClosed(for: app)
                case .superseded, .abandoned:
                    // Stays hidden and locked; opening it again asks again.
                    self.lockGuard.cardClosed(for: app)
                }
            },
            dismissed: { [weak self] result in
                self?.notchDismissed(after: result)
            }
        )
    }

    /// Makes sure the unlocked app actually shows up. A closed window (the app
    /// still running) or a window on another desktop stays out of sight after
    /// activating, so reopen it as a Dock click would.
    private func showAfterUnlock(_ app: NSRunningApplication) {
        DispatchQueue.main.asyncAfter(deadline: .now() + LockPolicy.reopenCheckDelay) {
            guard !app.isTerminated, let url = app.bundleURL else { return }
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let userMovedOn = front != app.processIdentifier && front != ProcessInfo.processInfo.processIdentifier
            guard LockPolicy.shouldReopenAfterUnlock(
                hasWindowOnScreen: LockGuard.hasWindowOnScreen(pid: app.processIdentifier),
                userMovedOn: userMovedOn
            ) else { return }
            lockLog.notice("\(app.bundleIdentifier ?? "?", privacy: .public) shows no window after unlock; reopening it")
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.addsToRecentItems = false
            configuration.promptsUserIfNeeded = false
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
                if let error {
                    lockLog.error("Reopening after unlock failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    /// Remembers the last ordinary app the user was in (not a locked one, not us).
    private func notePrevious(_ app: NSRunningApplication) {
        guard app.activationPolicy == .regular, let id = app.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, !mustStayHidden().contains(id) else { return }
        previousApp = app
    }

    private func notchDismissed(after result: NotchResult) {
        // After Esc, go back to the app the user came from, unless our own window
        // is up. macOS switches to that app's Space, which also leaves a locked
        // full-screen app's Space: macOS won't hide a full-screen app, and Finder
        // (the fallback) often has no window to switch Spaces to.
        guard result == .cancelled,
              !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) else { return }
        let back = previousApp.flatMap { $0.isTerminated ? nil : $0 }
            ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        back?.activate(options: [])
        // Never NSApp.hide(nil) here: a hidden AppLock can't reliably unhide
        // itself later, and then the next card is never drawn.
    }

    private func appTerminated(_ app: NSRunningApplication) {
        if let id = app.bundleIdentifier {
            if sessionUnlocked.remove(id) != nil {
                lockLog.notice("Relocked \(id, privacy: .public): quit")
            }
        }
        presence.stop(app)
        if notch.currentApp?.processIdentifier == app.processIdentifier {
            notch.dismiss(result: .abandoned)
        }
    }

    private func challengeFrontmost() {
        if let front = NSWorkspace.shared.frontmostApplication {
            challenge(front, freshLaunch: false)
        }
    }

    // MARK: - Helpers

    private func observe(
        _ center: NotificationCenter,
        _ name: Notification.Name,
        handler: @escaping (NSRunningApplication) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { handler(app) }
        }
        tokens.append((center, token))
    }

    private func observeEvent(_ center: NotificationCenter, _ name: Notification.Name, handler: @escaping (Notification) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
            MainActor.assumeIsolated { handler(note) }
        }
        tokens.append((center, token))
    }
}
