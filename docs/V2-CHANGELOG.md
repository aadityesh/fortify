# Fortify 2.0: change log

Fortify 2.0 makes the app customizable. The work is split into ten steps, each
built, tested and checked in the app before the next one starts. This file logs
every change; `CHANGELOG.md` gets the short user-facing summary at release.

## Plan

| Step | What | Status |
|---|---|---|
| 1 | Shared rules model (groundwork) | Done |
| 2 | Lock options for each app: relock timing, unlock method, grace period | Next |
| 3 | Idle relock and "Pause locking" | Planned |
| 4 | More shortcuts: Lock all, Unlock all, Pause | Planned |
| 5 | Lock profiles | Planned |
| 6 | Schedules and conditions (time, Wi-Fi, Focus) | Planned |
| 7 | Choose what the menu bar shows | Planned |
| 8 | Lock card look | Planned |
| 9 | Security: passcodes, attempt limits, attempt log | Planned |
| 10 | Export and import settings | Planned |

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
