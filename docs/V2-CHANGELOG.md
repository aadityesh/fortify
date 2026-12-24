# Fortify 2.0: change log

Fortify 2.0 makes the app simpler to trust and easier to set up. The work is
split into steps, each built, tested and checked in the app before the next one
starts. This file logs every change; `CHANGELOG.md` gets the short
user-facing summary at release.

## Plan

| Step | What | Status |
| --- | --- | --- |
| 1–3 | Simpler locking: one leave rule, an away time, no per-app options | Done |
| 4 | Lock All shortcut | Done |
| 7 | Menu bar: lock unlocked apps one by one | Done |
| 8 | Lock card: hide the app, add a message | Done |
| 9 | Security: letters-and-numbers passcode, wrong PIN log | Done |
| 10 | Export and import settings | Planned |

- **Dropped:** step 5 (lock profiles) and step 6 (schedules and conditions).
  They add more rules to reason about, which is what the simplification
  removes.

- **Step 9 scope:** two of the four planned parts were already in 1.0, so
  only the passcode and the log were built:
  - **Attempt limit:** after 5 wrong PINs in a row, unlocking pauses for 2
    seconds, doubling up to 60 (`PINAttemptThrottle`). Unchanged.
  - **Mac password:** "Forgot PIN?" confirms your Mac password, then you
    choose a new PIN. Unchanged.
- **Step 8 scope:** hiding the app and a message only. Accent colour, blur
  strength and card position were dropped: they change looks, not what the
  card does, and each is one more setting.
- **Step 7 scope:** no new setting. Instead of choosing what the menu
  shows, the menu shows what's useful now: the unlocked apps.
- **Step 4 scope:** only a Lock All shortcut. "Unlock all" would weaken the
  lock, and Pause no longer exists.

---

## Step 9: Passcode and wrong PIN log

### For users

- **Letters and numbers:** when you create or change your PIN, a third
  choice sits next to 4 and 6 digits. It takes 6 to 12 letters and numbers;
  capitals don't matter, so Caps Lock can't lock you out. Type it on the lock
  card the same way as a PIN: it checks once the last character is typed.
- **Settings → Unlocking → Wrong PIN attempts:** each wrong PIN, on the lock
  card or in Fortify's window, with the app and the time. It keeps the last
  20, newest first; **Clear** empties it.
- Your current PIN keeps working. Settings now says "4 digits" or
  "9 letters and numbers".

### How it works

- **Rules** ([Passcode.swift](../Sources/AppLock/Services/Passcode.swift)):
  which keys a PIN takes, lowercasing before hashing and checking (digits
  are unchanged, so existing hashes still match), and the 6–12 length.
- **Log** ([FailedUnlock.swift](../Sources/AppLock/Services/FailedUnlock.swift)):
  date and app name, newest first, at most 20.
- **Store** ([LockStore.swift](../Sources/AppLock/Services/LockStore.swift)):
  `pinHasLetters` (key `pinHasLetters`, set from the PIN chosen) and
  `failedUnlocks` (key `failedUnlocks`, JSON). `verify(_:app:)` records each
  wrong PIN and logs "Wrong PIN for <app>". Attempts made during the pause
  aren't checked, so they aren't recorded.
- **Typing** ([Components.swift](../Sources/AppLock/Views/Components.swift),
  [NotchPanelController.swift](../Sources/AppLock/Notch/NotchPanelController.swift)):
  letter keys are taken only when the PIN has letters. While choosing a
  passcode the dots grow as you type; Return or Continue finishes it.
- **Choosing** ([SetupPinView.swift](../Sources/AppLock/Views/SetupPinView.swift)):
  the shared PIN flow (onboarding, Change PIN, Forgot PIN) has the third
  choice. Forgot PIN on the lock card keeps the current length and kind.

### Tests

- New [PasscodeTests.swift](../Tests/PresencePolicyTests/PasscodeTests.swift)
  (7 tests): allowed keys, capitals, length, the summary, and the log's
  order, cap and JSON. `Package.swift` adds both files to the test target.
- 88 tests pass; the app builds.

---

## Step 8: Lock card

### For users

- **Settings → Lock card** (new section):
  - **Show the app's name and icon** (on by default). Off: the card says
    "This app is locked" and shows Fortify's mark, so people nearby can't
    see which app you tried to open.
  - **Message**: shown on the card instead of "Unlock to open it", for
    example "Ask Aadi before opening". Up to 60 characters, one line; empty
    for none. A wrong-PIN message still takes its place while it shows.

### How it works

- **Text** ([LockCard.swift](../Sources/AppLock/Services/LockCard.swift)):
  `cleaned(_:)` makes the message one trimmed line of at most 60 characters;
  `title(appName:showsApp:)`.
- **Store** ([LockStore.swift](../Sources/AppLock/Services/LockStore.swift)):
  `cardShowsApp` (key `cardShowsApp`, default true) and `cardMessage` (key
  `cardMessage`, stored as typed, cleaned when shown).
- **Card** ([NotchPanelController.swift](../Sources/AppLock/Notch/NotchPanelController.swift),
  [NotchLockView.swift](../Sources/AppLock/Notch/NotchLockView.swift)):
  `present` takes `showsApp` and `note`; the model drops the icon when the
  app is hidden.
- **Settings** ([SettingsView.swift](../Sources/AppLock/Views/SettingsView.swift)):
  the message field caps its length as you type and cleans it on Return.

### Tests

- New [LockCardTests.swift](../Tests/PresencePolicyTests/LockCardTests.swift)
  (3 tests): trimming to one line, the length limit, and the title with the
  app hidden. `Package.swift` adds `LockCard.swift` to the test target.
- 74 tests pass; the app builds.

---

## Step 7: Menu bar

### For users

- **Unlocked Now**: the menu lists each protected app that's unlocked, with
  its icon. Click **Lock WhatsApp** (for example) to lock just that one.
  - In front: it locks as with the lock shortcut, and you're back in the
    app you were in before.
  - Behind: it's hidden and asks again when opened.
  - Nothing unlocked: the section isn't shown.
- **Lock All Apps Now** shows its shortcut (⌃⇧⌘L by default). Keys a menu
  can't print, such as F5 or Space, aren't shown.
- Locking from the menu works while Fortify itself is locked.

### How it works

- **Menu** ([AppDelegate.swift](../Sources/AppLock/AppDelegate.swift)):
  rebuilt each time it opens (`NSMenuDelegate.menuNeedsUpdate`).
- **Monitor** ([AppMonitor.swift](../Sources/AppLock/Services/AppMonitor.swift)):
  - `unlockedApps`: running protected apps unlocked this session, one per
    bundle ID, sorted by name.
  - `lock(_:)`: the app in front goes through `lockInFront` (shared with the
    lock shortcut, which alone also posts its notification); any other is
    relocked and hidden. Logged as "Relocked …: menu bar".
- **Key combos** ([KeyCombo.swift](../Sources/AppLock/Services/KeyCombo.swift)):
  `menuKey`, the character a menu item shows for the shortcut.

### Tests

- 1 new in [KeyComboTests.swift](../Tests/PresencePolicyTests/KeyComboTests.swift):
  `menuKey` for letters and digits, and nil for F5, Space and arrows.
- 71 tests pass; the app builds.

---

## Step 4: Lock All shortcut

### For users

- **Settings → Locking → Lock all shortcut**: locks every protected app and
  Fortify's own window from anywhere, like "Lock All Apps Now" in the menu
  bar. The default is **⌃⇧⌘L** (the lock shortcut plus ⇧). Click to record
  another; Delete turns it off.
- The lock shortcut row is now called **Lock app shortcut**.
- The two shortcuts can't be the same: recording one that the other uses
  says so and waits for another.
- If another app already has the shortcut, the row says so, as the lock
  shortcut does.

### How it works

- **Hot keys** ([GlobalHotKey.swift](../Sources/AppLock/Services/GlobalHotKey.swift)):
  each shortcut has its own ID. Carbon passes every hot key to every
  handler, so each one now checks the ID and passes on presses that aren't
  its own. Without this, either shortcut would have run both actions.
- **Store** ([LockStore.swift](../Sources/AppLock/Services/LockStore.swift)):
  `lockAllShortcut` (key `lockAllShortcut`, JSON as for `lockShortcut`;
  never set means the default, off is stored as null), `lockAllShortcutRefused`.
- **Monitor** ([AppMonitor.swift](../Sources/AppLock/Services/AppMonitor.swift)):
  the shortcut runs `relockAll()` and `onLockAll`, which locks the main
  window. Recording either shortcut lets go of both meanwhile.
- **Key combos** ([KeyCombo.swift](../Sources/AppLock/Services/KeyCombo.swift)):
  `lockAllDefault` and `sameKeys(as:)`, which compares the key and modifiers
  but not the printed label.
- **UI**: [ShortcutRecorder.swift](../Sources/AppLock/Views/ShortcutRecorder.swift)
  takes a `conflict` check and a VoiceOver name;
  [SettingsView.swift](../Sources/AppLock/Views/SettingsView.swift) has the new row.

### Tests

- 2 new in [KeyComboTests.swift](../Tests/PresencePolicyTests/KeyComboTests.swift):
  the Lock All default is valid and differs from the lock shortcut, and
  `sameKeys` ignores the label.
- 70 tests pass; the app builds. Settings rendered and checked.

---

## Simpler locking (replaces steps 1–3)

### Why

- Steps 1–3 added per-app lock options, a relock delay, a full-screen time,
  an away time (global and per app) and Pause. They overlapped. When an app
  did or didn't lock, there was no way to tell which setting decided it.
- In testing, an app kept an old "After 1 minute" option of its own and
  ignored Settings, which looked like a bug.

### The rules now

- Each app is protected or not. There are no per-app options.
- An unlocked app locks again when:
  1. **You leave it** (minimize, hide, or close its windows). On/off in
     Settings, on by default, as in 1.x.
  2. **You're away**: no keyboard, mouse or trackpad input for the away time.
  3. **Always**: sleep, screen lock, Lock All, the lock shortcut, or the app
     quitting.
- Switching to another app or desktop never locks.

### For users

- **Settings → Locking**:
  - **Lock when I leave an app**: a switch again (it was a timing menu in
    step 2).
  - **Lock when I'm away**: Never, after 1, 5, 15 or 30 minutes, or
    **Custom…**, which shows a minutes field (1 to 1440). The default is
    **5 minutes**. Every unlocked app and Fortify's own window lock.
  - The full-screen time row is gone: an app open on another desktop stays
    unlocked until one of the rules above applies.
- **Removed**:
  - Lock Options (right-click menu and sheet) and "Own lock options" labels.
  - The relock delay.
  - Pause, its button, the paused card, and the menu bar's Resume item and
    dimmed icon.
- **Kept**: Touch ID on/off, PIN, the lock shortcut, the grid with check
  marks, the menu bar menu, and the closed-window fix (below).

### How it works

- **Store** ([LockStore.swift](../Sources/AppLock/Services/LockStore.swift)):
  three plain settings, `useTouchID`, `relockWhenLeaving` (with
  `onRelockWhenLeavingChange`) and `awayLockAfter` (seconds, 0 = never).
- **Away time** ([AwayLock.swift](../Sources/AppLock/Services/AwayLock.swift)):
  the default, the menu's presets, `isDue(idleSeconds:after:)`, custom minutes
  clamped to 1–1440, and menu titles. `DurationText` moved here.
- **Monitor** ([AppMonitor.swift](../Sources/AppLock/Services/AppMonitor.swift)):
  - Leaving the screen and ⌘H relock if `relockWhenLeaving` is on; otherwise
    the log says the app stays unlocked.
  - Turning the switch on watches unlocked apps again, so any already off
    screen lock at once.
  - Every 5 s it reads the seconds since the last input
    (`CGEventSource.secondsSinceLastEventType`, no permission needed). Past
    the away time, once per idle stretch, every unlocked app locks and hides
    (as on screen lock, no card), and `onAway` locks the main window.
  - Pending relocks, pause handling and per-app lookups are gone.
- **Watcher and policy** ([PresenceWatcher.swift](../Sources/AppLock/Services/PresenceWatcher.swift),
  [PresencePolicy.swift](../Sources/AppLock/Services/PresencePolicy.swift)):
  the full-screen expiry and `actionAfterLeaving` are gone.
- **Removed files**: `LockRules.swift`, `AppLockOptionsView.swift`,
  `LockRulesTests.swift`. Also `AppState.lockOptionsApp` and the AppKit
  pop-up menu helpers added for Pause.

### Saved settings

- Keys: `useTouchID`, `relockWhenLeaving` (both as in 1.x) and the new
  `awayLockAfter` (seconds).
- **Upgrading from 1.x**: Touch ID and the leave switch carry over. The away
  time starts at 5 minutes. The 1.x `fullScreenUnlockDuration` key is no
  longer read.
- The `lockRules` key from 2.0 development builds is deleted on launch.

### Tests

- New [AwayLockTests.swift](../Tests/PresencePolicyTests/AwayLockTests.swift):
  the 5-minute default, when the away lock is due, custom minutes clamping,
  and titles.
- [PresencePolicyTests.swift](../Tests/PresencePolicyTests/PresencePolicyTests.swift):
  relock-delay and full-screen expiry tests removed; a new test checks that an
  app on another desktop stays unlocked.
- 68 tests pass; the app builds. Settings rendered with the default and with
  a custom 12 minutes and checked.

---

## Kept from step 2 testing

### Main window

- **Right-click menu updates at once.** The menu reads the app's state where
  the row is drawn, so it's rebuilt when the app is protected or unprotected
  (macOS keeps a context menu built once).
- **Grid is the default layout**, with categories on. The layout switcher
  reads grid, cards, list. Saved choices are kept.
- **Grid selection mark.** Hovering a tile shows an empty ring with a faint
  tick in its top-right corner; a protected app shows a filled circle with a
  tick.

### Apps that keep windows after closing them (every app, not one)

- **Problem:** an unlocked app that left the screen right as the desktop
  (Space) changed counted as "open on another desktop" if WindowServer still
  listed any of its windows. Many apps keep windows after they're closed:
  Catalyst apps (WhatsApp), Electron apps, apps that keep running after ⌘Q.
  They then stayed unlocked instead of relocking.
- **Fix** ([PresencePolicy.swift](../Sources/AppLock/Services/PresencePolicy.swift),
  [PresenceWatcher.swift](../Sources/AppLock/Services/PresenceWatcher.swift)):
  - The watcher remembers the windows (by WindowServer ID) each app had on
    screen while unlocked, from the first moments after unlocking on.
  - Only one of those can count as "on another desktop". A window that was
    closed is gone from WindowServer, so the app relocks.
  - Strips and leftovers smaller than 200 × 200 never count.
  - Before any window was seen, only full-size windows count.
- **Still a limit:** an app that hides a closed window but keeps the same
  window looks like one on another desktop without private APIs. It locks
  when you're away or the Mac sleeps.
- **Logging:** the watcher logs each decision when it changes (category
  `presence`): watching, on screen, waiting for a first window, kept as on
  another desktop, off screen, stopped.
- **Tests:** 4 in [PresencePolicyTests.swift](../Tests/PresencePolicyTests/PresencePolicyTests.swift):
  strips aren't windows, a closed window leaves nothing on another desktop, a
  shown window on another desktop does, and the rule before any was seen.
