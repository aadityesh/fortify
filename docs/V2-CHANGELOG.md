# Fortify 2.0: change log

Fortify 2.0 makes the app customizable. The work is split into ten steps, each
built, tested and checked in the app before the next one starts. This file logs
every change; `CHANGELOG.md` gets the short user-facing summary at release.

## Plan

| Step | What | Status |
|---|---|---|
| 1 | Shared rules model (groundwork) | Done |
| 2 | Lock options for each app: relock timing, unlock method (grace period folded into relock timing) | Done |
| 3 | Idle relock and "Pause locking" | In progress |
| 4 | More shortcuts: Lock all, Unlock all, Pause | Planned |
| 5 | Lock profiles | Planned |
| 6 | Schedules and conditions (time, Wi-Fi, Focus) | Planned |
| 7 | Choose what the menu bar shows | Planned |
| 8 | Lock card look | Planned |
| 9 | Security: passcodes, attempt limits, attempt log, unlock with the Mac password (moved from step 2) | Planned |
| 10 | Export and import settings | Planned |

---

## Step 2 fixes from in-app testing

### For users

- **Right-click menu updates at once.** After protecting an app, its menu
  sometimes had no "Lock Options…" until the window was resized. The menu
  now reads the app's state where the row is drawn, so it's rebuilt when the
  app is protected or unprotected (macOS keeps a context menu built once).
- **Lock Options has Cancel and Save.** Changes apply only on Save. Save is
  grey until something changes, then turns green; Return saves, Esc cancels.
  "Use Settings for Everything" is also applied on Save.
- **Grid is the default layout**, with categories on. The layout switcher
  now reads grid, cards, list. Saved choices are kept.
- **Grid selection mark.** The lock badge under the icon is gone. Hovering a
  tile shows an empty ring with a faint tick in its top-right corner; a
  protected app shows a filled circle with a tick.

### Apps that keep windows after closing them (every app, not one)

- **Problem:** an unlocked app that left the screen right as the desktop
  (Space) changed counted as "open on another desktop" if WindowServer still
  listed any of its windows. Many apps keep windows after they're closed:
  Catalyst apps (WhatsApp), Electron apps, apps that keep running after ⌘Q.
  They then stayed unlocked for the full-screen time (5 minutes) instead of
  relocking. Seen with WhatsApp at 20:28 and 20:31 during testing.
- **Fix** ([PresencePolicy.swift](../Sources/AppLock/Services/PresencePolicy.swift),
  [PresenceWatcher.swift](../Sources/AppLock/Services/PresenceWatcher.swift)):
  - The watcher remembers the windows (by WindowServer ID) each app had on
    screen while unlocked, from the first moments after unlocking on.
  - Only one of those can count as "on another desktop". A window that was
    closed is gone from WindowServer, so the app relocks.
  - Strips and leftovers smaller than 200 × 200 never count (toolbar strips
    at a screen edge, a closed window's leftovers).
  - Before any window was seen, only full-size windows count.
- **Still a limit:** an app that hides a closed window but keeps the same
  window is indistinguishable from one on another desktop without private
  APIs; it relocks when the full-screen time runs out, as before.
- **Logging:** the watcher logs each decision when it changes (category
  `presence`): watching, on screen, waiting for a first window, kept as on
  another desktop, off screen, stopped. AppMonitor also logs "stays unlocked"
  and "Relocked: quit".

### Tests

- 4 new in [PresencePolicyTests.swift](../Tests/PresencePolicyTests/PresencePolicyTests.swift):
  strips aren't windows, a closed window leaves nothing on another desktop, a
  shown window on another desktop does, and the rule before any was seen.
- 89 tests pass; the app builds. Grid and Lock Options rendered and checked.

---

## Step 2: Lock options for each app

Right-click a protected app → **Lock Options…** to give it its own relock
timing, full-screen time and unlock method. Each one can stay on "Same as
Settings", so later changes in Settings still reach it.

### For users

- **Lock Options sheet** ([AppLockOptionsView.swift](../Sources/AppLock/Views/AppLockOptionsView.swift)):
  - **Relock when I leave it**: Right away, after 1, 5 or 15 minutes, after
    1 hour, or only when the Mac sleeps or locks.
  - **In full screen**: how long it stays unlocked on another desktop.
  - **Unlock with**: Touch ID or PIN, or PIN only.
  - **Use Settings for Everything** puts the app back on Settings.
- **Settings**: "Relock when I leave an app" is now a menu with the same
  timings, instead of an on/off switch. On is "Right away", off is "Only when
  my Mac sleeps or locks", so 1.x settings keep their meaning.
- **App list**: an app with its own options reads "Protected · Own lock
  options" (list and cards layouts).
- Turning protection off keeps the app's options for when it's protected again.

### Scope changes from the plan

- **Grace period folded into relock timing.** "Relock 5 minutes after I leave"
  and "don't ask again within 5 minutes of unlocking" overlap almost entirely;
  two controls for one idea would confuse. A delay never outlives sleep,
  screen lock, Lock all or the lock shortcut.
- **Unlocking with the Mac password moved to step 9.** It needs a new mode on
  the lock card, which belongs with the passcode work.

### How it works

- **Model** ([LockRules.swift](../Sources/AppLock/Services/LockRules.swift)):
  - New setting `relockDelay` (seconds, 0 = right away), used when
    `relockWhenLeaving` is on.
  - `RelockTiming` (`.immediately`, `.after(seconds)`, `.onSleepOrLock`) is
    the one choice the user makes; it reads and writes both stored fields. An
    app's rule always sets both together, so it never mixes its own choice
    with the global delay.
  - `UnlockMethod` (`.touchIDOrPIN`, `.pinOnly`) maps to `useTouchID`.
  - `DurationText` writes durations ("5 minutes", "1 hour") for menus.
- **Decision** ([PresencePolicy.swift](../Sources/AppLock/Services/PresencePolicy.swift)):
  `actionAfterLeaving(settings, fullscreenGraceExpired:)` returns relock now,
  relock after a delay, or stay unlocked. It replaces
  `shouldRelockAfterLeaving`. The full-screen time is its own timer, so it
  relocks at once with no extra delay.
- **Relocking** ([AppMonitor.swift](../Sources/AppLock/Services/AppMonitor.swift)):
  - Leaving the screen and ⌘H now go through one path, `appLeftScreen`.
  - A delayed relock waits in `pendingRelocks` (one per app). If the app is
    back on screen first, it's cancelled. When the delay ends, an app that's
    on screen is kept and watched again; otherwise it relocks and hides.
  - Sleep, screen lock, Lock all, the lock shortcut and quitting the app
    cancel waiting relocks.
  - Changing an app's relock timing drops its waiting relock and watches it
    again, so the new timing applies.
- **Watcher** ([PresenceWatcher.swift](../Sources/AppLock/Services/PresenceWatcher.swift)):
  new `onOnScreen` callback, called on each check that sees a window.
- **Lock card**: already reads each app's `useTouchID` (step 1).
- **Shared layout**: `SettingsSection`, `SettingsRow` and `SettingsDivider`
  moved from `SettingsView` into [Components.swift](../Sources/AppLock/Views/Components.swift),
  so Settings and Lock Options look the same.
- `AppState.lockOptionsApp`: the app whose sheet is open.

### Saved settings

- New optional field `relockDelay` in `global` and in each app's rule:
  ```json
  "overrides": { "com.tinyspeck.slackmacgap": { "relockWhenLeaving": true, "relockDelay": 300, "useTouchID": false } }
  ```
- Step 1 data has no `relockDelay` and reads as 0 (right away). A negative
  value reads as 0.
- `LockStore.relockWhenLeaving` is replaced by `relockTiming`.

### Tests

- 8 new in [LockRulesTests.swift](../Tests/PresencePolicyTests/LockRulesTests.swift):
  relock timing and its stored fields, an app's timing ignoring the global
  delay, unlock method, step 1 data, negative delays, menu choices keeping an
  unlisted value in order, duration text.
- [PresencePolicyTests.swift](../Tests/PresencePolicyTests/PresencePolicyTests.swift):
  the relock test now uses `actionAfterLeaving`, plus a new delay test.
- 85 tests pass; the app builds. Lock Options and Settings were rendered in
  light and dark through the screenshot studio and look right.

### Check in the app

1. Settings → "Relock when I leave an app" shows "Right away" (or "Only when
   my Mac sleeps or locks" if you had it off).
2. Right-click a protected app → Lock Options… → "After 1 minute". Unlock
   it, minimize it, open it again within the minute: no lock card. Minimize
   again and wait over a minute: it asks again.
3. Same app, "Unlock with: PIN only": the lock card shows no Touch ID. Other
   apps still offer it.
4. Set a delay, leave the app, then lock the screen: it asks again at once.
5. "Use Settings for Everything": the "Own lock options" label goes away.

---

## Step 1: Shared rules model

Groundwork for steps 2, 5, 6 and 10. Nothing changes for users: every setting
works as in 1.0.1 and existing settings carry over.

### What changed

- **New `LockRules` model** ([LockRules.swift](../Sources/AppLock/Services/LockRules.swift)):
  - `LockSettings`: every lock setting with a value (relock when leaving,
    full-screen unlock time, Touch ID).
  - `LockRule`: one app's changes. A setting left empty follows the global one,
    so changing a global setting still reaches every app that hasn't set its own.
  - `LockRules`: the global settings plus a rule for each app, keyed by bundle ID.
    `settings(for:)` gives the settings in force for an app.
- **`LockStore`** ([LockStore.swift](../Sources/AppLock/Services/LockStore.swift)):
  - Holds one `rules` value instead of three separate settings.
  - `useTouchID`, `relockWhenLeaving` and `fullScreenUnlockDuration` keep their
    names and now set the global settings, so Settings and setup are unchanged.
  - New: `settings(for:)`, `rule(for:)`, `setRule(_:for:)`.
  - `onRelockWhenLeavingChange` and `onFullScreenUnlockDurationChange` are
    replaced by `onRulesChange(old, new)`.
- **The lock now reads each app's own settings**:
  - Relocking when an app leaves the screen or is hidden with ⌘H
    ([AppMonitor.swift](../Sources/AppLock/Services/AppMonitor.swift)).
  - How long a full-screen app stays unlocked on another desktop
    ([PresenceWatcher.swift](../Sources/AppLock/Services/PresenceWatcher.swift):
    `fullScreenUnlockDuration` is now a lookup per app instead of one value).
  - Whether the lock card offers Touch ID.
- **Watches restart only when needed**: when settings change, an unlocked app
  is watched again only if its relock setting changed, so its full-screen
  timer isn't reset by unrelated changes (as in 1.0.1).

### Saved settings

- New UserDefaults key `lockRules`, holding JSON:
  ```json
  {
    "version": 1,
    "global": { "relockWhenLeaving": true, "fullScreenUnlockDuration": 300, "useTouchID": true },
    "overrides": { "com.example.app": { "useTouchID": false } }
  }
  ```
- **Moving over from 1.x**: on first launch without `lockRules`, the 1.x keys
  `relockWhenLeaving`, `fullScreenUnlockDuration` and `useTouchID` are read
  into `global`. A key that was never set takes the standard value, as in 1.x.
- The 1.x keys are not deleted, so going back to 1.0.1 still works (with the
  settings from before the upgrade).
- **Changes between versions**:
  - A setting added later and missing from saved data takes the standard value.
  - Fields a newer version adds are ignored by older ones.
  - Unreadable data falls back to the 1.x keys.
- Apps with no changes of their own are never stored.

### Tests

- New [LockRulesTests.swift](../Tests/PresencePolicyTests/LockRulesTests.swift),
  14 tests: resolving settings, app changes versus global ones, removing empty
  rules, saving and reading back, missing and unknown fields, unreadable data,
  moving 1.x settings over.
- `Package.swift`: `LockRules.swift` added to the test target.
- 76 tests pass; the app builds.

### Check in the app

1. Install the build over 1.0.1 with non-default settings (for example Touch ID
   off and full-screen time 15 minutes); they should be unchanged in Settings.
2. Toggle each setting in Settings, quit, reopen: the change is kept.
3. `defaults read com.aadi.applock lockRules` shows the JSON above.
