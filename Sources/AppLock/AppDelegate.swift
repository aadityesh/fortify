import AppKit
import SwiftUI

@main
@MainActor
enum AppLockMain {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, NSMenuDelegate {
    let state = AppState()
    private var monitor: AppMonitor?
    private var window: NSWindow?
    private var slashMonitor: Any?
    private var statusItem: NSStatusItem?
    private var launchedAsLoginItem = false

    // MARK: - Lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Only readable while the launch Apple Event is being handled.
        launchedAsLoginItem = Self.detectLoginLaunch()
        NSApp.mainMenu = Self.buildMainMenu(target: self)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if isRenderingScreenshots {
            ScreenshotStudio.run(state: state)
            return
        }
        #endif
        // Accessibility calls are synchronous; the default 6s timeout would let one
        // hung app freeze Fortify (and the lock card) for seconds at a time.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
        state.applyTheme()
        // The app may have moved or been renamed since start-at-login was turned on;
        // registering again points the login item at this copy.
        if state.store.hasPIN, LoginItem.isEnabled { LoginItem.refresh() }
        state.catalog.reload()

        let monitor = AppMonitor(store: state.store)
        monitor.onSessionLocked = { [weak self] in self?.state.lock(reason: "screen locked or Mac slept") }
        monitor.onAway = { [weak self] in self?.state.lock(reason: "away from the Mac") }
        monitor.onLockAll = { [weak self] in self?.state.lock(reason: "Lock All shortcut") }
        monitor.onWillPresentCard = { [weak self] in self?.closeWindowOnOtherSpace() }
        monitor.start()
        self.monitor = monitor
        state.onPreviewLockCard = { [weak monitor] in monitor?.previewCard() }
        Telemetry.shared.start(state: state)
        Updater.shared.start(state: state)
        // An update chosen while Fortify is locked waits for Touch ID or the PIN.
        NotificationCenter.default.addObserver(forName: .fortifyShowMainWindow, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.showMainWindow() }
        }

        installSlashShortcut()

        state.onMenuBarIconChange = { [weak self] show in self?.setMenuBarIcon(visible: show) }
        setMenuBarIcon(visible: state.showMenuBarIcon)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.state.allowQuit = true }
        }

        // The login item starts Fortify at sign-in. "Reopen windows when logging
        // back in" would start it too, and that launch isn't marked as a login
        // launch, so it showed the window and asked for the PIN at every start.
        if LoginItem.isEnabled { NSApp.disableRelaunchOnLogin() }

        if state.store.hasPIN && launchedAsLoginItem {
            // Silent start: no window, no Dock icon, just guarding.
            lockLog.notice("Started at login: no window")
            NSApp.setActivationPolicy(.accessory)
        } else {
            showMainWindow()
        }
    }

    /// Opening AppLock again (Spotlight, Finder, Launchpad) brings the window back.
    func applicationDidBecomeActive(_ notification: Notification) {
        state.recheckAccessibility()
    }

    /// ⌘H hides the window, so it needs unlocking again.
    func applicationDidHide(_ notification: Notification) {
        state.lock(reason: "Fortify hidden")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Quitting turns the protection off, so it needs an unlocked session.
        let unlockedAndVisible = window?.isVisible == true && (state.phase == .unlocked || state.phase == .permissions)
        if state.allowQuit || !state.store.hasPIN || unlockedAndVisible {
            return .terminateNow
        }
        state.quitAfterUnlock = true
        showMainWindow()
        return .terminateCancel
    }

    // MARK: - Window

    func showMainWindow() {
        let window = self.window ?? makeWindow()
        self.window = window

        if !window.isVisible || window.isMiniaturized { state.lock(reason: "window reopened") }

        NSApp.setActivationPolicy(.regular)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        state.quitAfterUnlock = false
        state.lock(reason: "window closed")
        // Disappear from the Dock and app switcher; keep running in the background.
        // Destroy the window too: a closed window still belongs to its Space, and
        // activating Fortify for a lock card would make macOS switch to that
        // Space. It's rebuilt (at the saved position) when the app is reopened.
        let closing = notification.object as? NSWindow
        DispatchQueue.main.async { [weak self] in
            NSApp.setActivationPolicy(.accessory)
            guard let self, let closing, self.window === closing, !closing.isVisible else { return }
            closing.delegate = nil
            closing.contentView = nil
            self.window = nil
        }
    }

    /// Minimizing counts as leaving: the window comes back locked.
    func windowDidMiniaturize(_ notification: Notification) {
        state.lock(reason: "window minimized")
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = AppInfo.name
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: RootView.minWidth, height: 560)
        window.delegate = self
        window.contentView = NSHostingView(rootView: RootView().environment(state))
        window.center()
        window.setFrameAutosaveName("MainWindow")
        return window
    }

    /// Activating Fortify for a lock card would switch to the Space our
    /// window is on; close it instead (it's locked when reopened anyway).
    private func closeWindowOnOtherSpace() {
        guard let window, window.isVisible, !window.isOnActiveSpace else { return }
        window.close()
    }

    @objc func openSettings(_ sender: Any?) {
        // A quit asked for while locked is called off: the user now wants Settings.
        state.quitAfterUnlock = false
        showMainWindow()
        state.showSettings = true
    }

    // MARK: - Menu bar icon

    private func setMenuBarIcon(visible: Bool) {
        guard visible else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuBarIcon()
        item.button?.toolTip = AppInfo.name

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    /// Built each time it opens, so it lists the apps unlocked right now.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem?.menu else { return }
        menu.removeAllItems()
        if let version = Updater.shared.availableVersion {
            let update = menuItem("Update to \(AppInfo.name) \(version)…", #selector(checkForUpdates(_:)))
            // Green, like "ready"; an image in a menu title isn't tinted for dark menus.
            let style = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
                .applying(.init(paletteColors: [.white, .systemGreen]))
            if let icon = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(style) {
                update.attributedTitle = Self.menuTitle(update.title, icon: icon)
            }
            menu.addItem(update)
            menu.addItem(.separator())
        }
        menu.addItem(menuItem("Open \(AppInfo.name)", #selector(menuOpen)))
        menu.addItem(.separator())
        // Locking is always safe, so these work while Fortify is locked too.
        let unlocked = monitor?.unlockedApps ?? []
        if !unlocked.isEmpty {
            menu.addItem(.sectionHeader(title: "Unlocked Now"))
            for app in unlocked {
                let item = menuItem("Lock \(app.localizedName ?? app.bundleIdentifier ?? "App")", #selector(menuLockApp(_:)))
                item.representedObject = app
                if let icon = Self.menuIcon(for: app) { item.attributedTitle = Self.menuTitle(item.title, icon: icon) }
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        let lockAll = menuItem("Lock All Apps Now", #selector(menuLockNow))
        Self.show(state.store.lockAllShortcut, on: lockAll)
        menu.addItem(lockAll)
        menu.addItem(.separator())
        menu.addItem(menuItem("Settings…", #selector(openSettings(_:))))
        menu.addItem(.separator())
        menu.addItem(menuItem("Quit \(AppInfo.name)…", #selector(menuQuit)))
    }

    @objc private func menuLockApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? NSRunningApplication else { return }
        Telemetry.shared.count(.lockAppMenu)
        monitor?.lock(app)
    }

    /// The app's icon as plain 16pt bitmaps (1x and 2x). `NSRunningApplication.icon`
    /// is an IconServices image: 32 lazily drawn reps up to 2048px (~54MB when
    /// archived), so render the pixels here and hand the menu only those.
    private static func menuIcon(for app: NSRunningApplication) -> NSImage? {
        let source = app.icon ?? app.bundleURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
        guard let source else { return nil }
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size)
        for scale in [1.0, 2.0] {
            var rect = NSRect(origin: .zero, size: size)
            guard let pixels = source.cgImage(
                forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)]
            ) else { continue }
            let rep = NSBitmapImageRep(cgImage: pixels)
            rep.size = size
            image.addRepresentation(rep)
        }
        return image.representations.isEmpty ? nil : image
    }

    /// The title with the icon in front of it. macOS 27 draws no
    /// `NSMenuItem.image` in this menu (an SF Symbol neither), but it draws
    /// an image inside the title. `title` stays plain text for VoiceOver.
    private static func menuTitle(_ title: String, icon: NSImage) -> NSAttributedString {
        let font = NSFont.menuFont(ofSize: 0)
        let attachment = NSTextAttachment()
        attachment.image = icon
        attachment.bounds = CGRect(x: 0, y: (font.capHeight - icon.size.height) / 2, width: icon.size.width, height: icon.size.height)
        let text = NSMutableAttributedString(attachment: attachment)
        text.append(NSAttributedString(string: "  " + title, attributes: [.font: font]))
        return text
    }

    /// Prints a shortcut next to a menu item, as macOS menus do.
    private static func show(_ combo: KeyCombo?, on item: NSMenuItem) {
        guard let combo, let key = combo.menuKey else { return }
        var mask: NSEvent.ModifierFlags = []
        if combo.modifiers.contains(.control) { mask.insert(.control) }
        if combo.modifiers.contains(.option) { mask.insert(.option) }
        if combo.modifiers.contains(.shift) { mask.insert(.shift) }
        if combo.modifiers.contains(.command) { mask.insert(.command) }
        item.keyEquivalent = key
        item.keyEquivalentModifierMask = mask
    }

    /// Fortify's fortress-and-keyhole mark, as a template image so the menu bar
    /// tints it for light and dark backgrounds like every other menu bar icon.
    private static func menuBarIcon() -> NSImage {
        let size = NSSize(width: 16, height: 17)
        let image = NSImage(size: size, flipped: true) { rect in
            // The mark spans x 0.2–0.8 and y 0.2–0.85 of its unit square; fit that span.
            let scale = min(rect.width / 0.6, rect.height / 0.65)
            let unit = CGRect(
                x: rect.midX - 0.5 * scale,
                y: rect.midY - 0.525 * scale,
                width: scale,
                height: scale
            )
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(FortressShape().path(in: unit).cgPath)
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = AppInfo.name
        return image
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    /// Sparkle's window: the update with its notes and Install, or "up to date".
    /// Installing quits Fortify, so while it's locked that waits for unlock.
    @objc func checkForUpdates(_ sender: Any?) {
        Updater.shared.checkForUpdates()
    }

    @objc private func menuOpen() {
        // As with Settings…: opening Fortify calls off a quit asked for while locked.
        state.quitAfterUnlock = false
        showMainWindow()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(focusSearch(_:)):
            return canFocusSearch
        case #selector(checkForUpdates(_:)):
            return Updater.shared.isAvailable
        default:
            break
        }
        return true
    }

    @objc private func menuLockNow() {
        Telemetry.shared.count(.lockAllMenu)
        monitor?.relockAll()
        state.lock(reason: "Lock All Apps Now")
    }

    /// Quitting turns protection off, so it goes through the normal check:
    /// it works while AppLock is unlocked, otherwise it opens the unlock screen.
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - "/" focuses search

    private func installSlashShortcut() {
        slashMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Only a Bool crosses the actor boundary; NSEvent isn't Sendable.
            let consumed = MainActor.assumeIsolated { self?.handleSlash(event) ?? false }
            return consumed ? nil : event
        }
    }

    private func handleSlash(_ event: NSEvent) -> Bool {
        guard event.charactersIgnoringModifiers == "/",
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
              let window, event.window === window,
              canFocusSearch,
              !(window.firstResponder is NSText) else { return false }
        state.searchFocusToken += 1
        return true
    }

    /// The app list is on screen with no sheet over it.
    private var canFocusSearch: Bool {
        window?.isKeyWindow == true && state.phase == .unlocked && !state.showSettings
    }

    /// Edit ▸ Find… (⌘F), the standard way in alongside "/".
    @objc func focusSearch(_ sender: Any?) {
        guard canFocusSearch else { return }
        state.searchFocusToken += 1
    }

    // MARK: - Helpers

    private static func detectLoginLaunch() -> Bool {
        if ProcessInfo.processInfo.arguments.contains("--background") { return true }
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == kAEOpenApplication,
           event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            return true
        }
        // macOS doesn't always mark a login item's launch. With Start at login
        // on, a launch right after sign-in is the login item's: had the user
        // opened Fortify by hand, the login item would already be running and
        // the window would come from reopen instead.
        if LoginItem.isEnabled, let signIn = consoleSignInDate(), Date().timeIntervalSince(signIn) < 90 {
            return true
        }
        return false
    }

    /// When this user last signed in at the Mac's own screen (utmpx, as `last` shows).
    private static func consoleSignInDate() -> Date? {
        let user = NSUserName()
        var latest: Date?
        setutxent()
        defer { endutxent() }
        while let entry = getutxent() {
            var record = entry.pointee
            guard record.ut_type == USER_PROCESS else { continue }
            let line = withUnsafeBytes(of: &record.ut_line) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            let name = withUnsafeBytes(of: &record.ut_user) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            guard line == "console", name == user else { continue }
            let date = Date(timeIntervalSince1970: TimeInterval(record.ut_tv.tv_sec))
            if latest.map({ date > $0 }) ?? true { latest = date }
        }
        return latest
    }

    private static func buildMainMenu(target: AppDelegate) -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(AppInfo.name)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        let updates = appMenu.addItem(withTitle: "Check for Updates…", action: #selector(AppDelegate.checkForUpdates(_:)), keyEquivalent: "")
        updates.target = target
        appMenu.addItem(.separator())
        let settings = appMenu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.openSettings(_:)), keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(AppInfo.name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu(appMenu))

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let find = edit.addItem(withTitle: "Find…", action: #selector(AppDelegate.focusSearch(_:)), keyEquivalent: "f")
        find.target = target
        main.addItem(submenu(edit))

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu(windowMenu))
        NSApp.windowsMenu = windowMenu

        return main
    }

    private static func submenu(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem()
        item.submenu = menu
        return item
    }
}
