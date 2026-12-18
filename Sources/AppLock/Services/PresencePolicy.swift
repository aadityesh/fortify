import Foundation

/// Small, deterministic rules for keeping unlock sessions safe across Spaces.
enum PresencePolicy {
    /// One of an app's windows as WindowServer lists it.
    struct ServerWindow: Equatable, Sendable {
        var id: UInt32
        var width: Double
        var height: Double
    }

    /// Smaller windows are strips and helpers (toolbars kept at a screen edge,
    /// a closed window's leftovers), not windows the user works in.
    static let minimumWindowSide: Double = 200

    static func isMainWindow(_ window: ServerWindow) -> Bool {
        window.width >= minimumWindowSide && window.height >= minimumWindowSide
    }

    /// The windows worth remembering from those an app has on screen.
    static func shownWindowIDs(_ onScreen: [ServerWindow]) -> Set<UInt32> {
        Set(onScreen.filter(isMainWindow).map(\.id))
    }

    /// The app's WindowServer windows that can be one it showed, now on
    /// another Space. Many apps keep windows after they're closed (Catalyst,
    /// Electron, apps that keep running after ⌘Q); those aren't on another
    /// Space, they're gone. So only a window that was on screen counts, by its
    /// ID. Before any was seen, any full-size window counts.
    static func windowsThatMayBeParked(shown: Set<UInt32>, inWindowServer: [ServerWindow]) -> [ServerWindow] {
        let main = inWindowServer.filter(isMainWindow)
        return shown.isEmpty ? main : main.filter { shown.contains($0.id) }
    }

    enum LeftScreenAction: Equatable {
        case relockNow
        /// Relock then, unless the user comes back to the app first.
        case relockAfter(TimeInterval)
        case stayUnlocked
    }

    /// An unlocked app left the screen (minimized, hidden, every window closed),
    /// or its full-screen time on another desktop ran out. That time is its own
    /// timer, so it relocks at once whatever the relock timing.
    static func actionAfterLeaving(_ settings: LockSettings, fullscreenGraceExpired: Bool) -> LeftScreenAction {
        if fullscreenGraceExpired { return .relockNow }
        switch settings.relockTiming {
        case .immediately: return .relockNow
        case .after(let seconds): return .relockAfter(seconds)
        case .onSleepOrLock: return .stayUnlocked
        }
    }

    /// How long a just-unlocked app may take to show its first window.
    static let firstWindowGrace: TimeInterval = 15

    /// Right after unlock, a slow-starting app (a web app, a cold launch) may not
    /// have drawn a window yet. That isn't "all windows closed", so don't relock
    /// until it has been on screen once, or the grace runs out (so an app that
    /// never shows a window doesn't stay unlocked indefinitely). Web apps always
    /// have a window, but some browsers draw it from the browser process rather
    /// than the web app's own, where it can't be seen; they wait with no limit
    /// and still relock on hide, quit (closing the window quits them), sleep,
    /// screen lock and "Lock all".
    static func shouldWaitForFirstWindow(
        hasBeenOnScreen: Bool,
        secondsSinceWatchStarted: TimeInterval,
        isWebApp: Bool = false
    ) -> Bool {
        !hasBeenOnScreen && (isWebApp || secondsSinceWatchStarted < firstWindowGrace)
    }

    /// A site installed as an app from a browser. Chromium browsers (Chrome,
    /// Edge, Brave, Opera, Vivaldi, Arc, …) install a small `app_mode_loader`
    /// stub whose Info.plist carries `CrAppModeShortcutID`; Safari's "Add to
    /// Dock" apps have bundle IDs under `com.apple.Safari.WebApp.`.
    static func isWebApp(bundleIdentifier: String?, executableName: String?, info: [String: Any]?) -> Bool {
        if info?["CrAppModeShortcutID"] != nil || executableName == "app_mode_loader" { return true }
        return bundleIdentifier?.hasPrefix("com.apple.Safari.WebApp.") == true
    }

    static func shouldKeepParkedUnlock(
        isParkedOnOtherSpace: Bool,
        hasAccessibilityWindows: Bool,
        hasUnminimizedWindow: Bool,
        hasWindowServerWindow: Bool,
        withinSpaceTransitionGrace: Bool,
        parkedUnlockExpired: Bool = false
    ) -> Bool {
        if parkedUnlockExpired { return false }
        if withinSpaceTransitionGrace { return true }
        guard isParkedOnOtherSpace else { return false }
        // Accessibility can briefly return a stale, destroyed AX window after
        // the user closes the last window. WindowServer is the source of truth
        // that a window still exists on another Space.
        return hasWindowServerWindow && (!hasAccessibilityWindows || hasUnminimizedWindow)
    }
}
