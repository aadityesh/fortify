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
| 11 | Anonymous usage reports, opt-in | Done |
| 12 | Updates in the app, What's New, About page | Done |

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

## 2.0.1: Lock card size, preview and picture size

### For users

- **Size** (Settings → Lock Card): Default, Small (85%), Medium (115%) or
  Large (130%). The whole card scales, contents included.
- **Preview** (Settings → Lock Card): the real card opens in the notch with
  the current settings and Calendar as a sample app. Esc or any PIN closes it.
- **Picture:** the row says what size looks sharp ("Best at 780 × 400 pixels
  or larger"), the open panel says the same, and a smaller picture gets an
  amber warning with its size.

### How it works

- `LockCard.CardSize` holds the scale; `LockCard.cardSize(notch:size:)` gives
  the card's points. The notch height isn't scaled, so the content always
  starts just below the notch. Small never gets narrower than the notch + 80.
- `NotchLockView` lays its content out at Default's size and applies
  `scaleEffect`, so nothing inside needs its own sizes.
- The recommended size is the card at the screen's scale, counted at 2× at
  least (the built-in Retina screen may be off with the lid closed), the
  largest over all screens, rounded up to tens. A picture is "small" when it
  must be enlarged by more than 10% to fill the card.
- The preview calls `NotchPanelController.present` with Fortify as the app,
  a sample name and icon, and `verify` that accepts anything: nothing is
  checked, so it can't be used to guess the PIN. It isn't counted in usage
  reports. It never replaces a real card; a real card replaces it.
- Saved as `cardSize` in UserDefaults ("default", "small", "medium", "large").

### Tested

- Unit tests: card sizes, content room at every size, picture size and the
  small-picture check (118 tests).
- Rendered Settings at Default, Small and Large, with and without a
  400 × 300 picture; opened the real card at Default and Large on screen.

---

## Step 12: Updates in the app, What's New, About

### For users

- **Update notice.** When a new version is out, the top of the app list says
  "Fortify 2.1 is available" with **Later** and **Update**. No window pops up
  on its own. The menu bar menu shows **Update to Fortify 2.1…**, and the
  Settings sidebar shows "Update to 2.1" with a red badge.
- **Update** opens the update window, with the notes and **Install**. One click
  downloads, checks, installs and restarts Fortify. Your PIN, apps and settings
  stay as they are.
  - If Fortify is locked when it would restart, the restart waits for Touch ID
    or the PIN. Restarting turns protection off for a moment.
- **Settings → General → Updates:**
  - The version, with **Check Now** (or **Update**).
  - **Check for updates automatically**: once a day, on by default.
- **App menu:** **Check for Updates…**
- **What's New.** After an update, the next time you unlock the window, a page
  shows what's new. **Skip** or **Continue** leads to a page asking for
  support:
  - **Support Fortify** (warm orange, red heart) opens getfortify.app/support.
  - **Not Now** closes it.
  - Each page shows once per version. A fresh install skips both; updating from
    1.x shows them.
- **Settings → About** (new page):
  - The version.
  - **Support Fortify**.
  - Email support@getfortify.app.
  - The developer on X (@mambacodes).
  - The website and the source on GitHub.
- **Start at login is silent again.** Fortify started at sign-in no longer opens
  its window and asks for the PIN. It guards from the menu bar, as intended.
  (From a user's email.)

### How it works

- **Sparkle 2.11** through Swift Package Manager in the Xcode project
  ([Updater.swift](../Sources/AppLock/Services/Updater.swift)).
  - Feed: the `appcast.xml` attached to the latest GitHub release.
  - Gentle reminders: scheduled checks that find an update don't show Sparkle's
    window. They set `availableVersion`, which drives the notice, the menu item
    and the badge.
  - `shouldPostponeRelaunchForUpdate` holds the restart while Fortify is
    locked, and runs it after unlock (`AppState.didAuthenticate` →
    `Updater.didUnlock`).
- **Info.plist:**
  - `SURequireSignedFeed` and `SUVerifyUpdateBeforeExtraction` on;
    `SUAllowsAutomaticUpdates` and `SUEnableSystemProfiling` off.
  - Checks every 86400 s.
  - Without `SUPublicEDKey`, the updater doesn't start and no update UI shows.
- **Signing** ([build.sh](../scripts/build.sh)): Sparkle ships ad-hoc signed.
  `Autoupdate`, `Updater.app`, the framework and then the app are re-signed
  with the app's identity, hardened runtime and timestamp. Its XPC services
  are removed (Fortify isn't sandboxed).
- **Releases:**
  - [make-dmg.sh](../scripts/make-dmg.sh) signs the stapled DMG with the
    release key, writes `build/appcast.xml` with
    [make_appcast.swift](../scripts/make_appcast.swift), and signs it.
  - [setup-updates.sh](../scripts/setup-updates.sh) makes the key once.
  - See [UPDATES.md](UPDATES.md).
- **Notes:** [WhatsNew.json](../Resources/WhatsNew.json) feeds both the What's
  New page ([WhatsNewView.swift](../Sources/AppLock/Views/WhatsNewView.swift))
  and the appcast. When to show it is in
  [ReleaseNotes.swift](../Sources/AppLock/Services/ReleaseNotes.swift)
  (`whatsNewLastSeenVersion`).
- **Version:** 2.0.0, build 3 (was 1.0.1, build 2).
- **Login launch** ([AppDelegate.swift](../Sources/AppLock/AppDelegate.swift)):
  - With Start at login on, `NSApp.disableRelaunchOnLogin()` stops "Reopen
    windows when logging back in" from also starting Fortify. That launch isn't
    marked as a login launch, so it showed the window.
  - A launch within 90 s of the console sign-in (utmpx) also counts as a login
    launch, for when macOS doesn't mark the login item's launch.

### Tests

- `ReleaseNotesTests`:
  - Version order.
  - When What's New shows: from 1.x, after an update, never on a fresh install,
    never twice, never after a downgrade, never with notes left over from
    another release.
  - The bundled notes decode and match `MARKETING_VERSION`.
- 109 unit tests pass. The Release build's signatures were checked: every
  Sparkle part is Developer ID, hardened runtime.
- **End to end, in the real app.** A test release was signed with a
  throwaway key and served from this Mac. Each step below worked:
  - 2.0.0 found 2.0.1 from the signed feed and showed the notice, the green
    menu item and the Settings badge.
  - **Update** opened Sparkle's window with the notes. Install downloaded the
    DMG and verified it.
  - With Fortify locked, **Install and Relaunch** opened the PIN screen ("Unlock
    to install the update") instead of quitting. After the PIN, it installed
    and relaunched as 2.0.1, still signed.
  - What's New 2.0.1 showed after unlock, then the support page. Esc skipped
    both.
  - General then said "Up to date" and the badge was gone.
- **Screenshots:** `Assets/marketing-v2/real/{light,dark}/` gained
  `whats-new`, `support`, `update-notice` and `settings-about`.

## Settings, laid out like System Settings

- **Why:** one long scrolling sheet made settings hard to find.
- **Now** ([SettingsView.swift](../Sources/AppLock/Views/SettingsView.swift)):
  Settings take over the main window. On the left are your name and the
  pages: General, Touch ID & PIN, Locking, Shortcuts, Lock Card and Privacy.
  On the right, each page opens with its icon, name and purpose, then its
  settings in rounded groups.
- **Badges:** "Accessibility is off" shows at the top of the sidebar with a
  red badge when it's missing (click to allow). Touch ID & PIN shows the
  number of wrong PIN attempts.
- **Moved:** Quit is now at the bottom of General. The last page you opened
  is remembered (`settingsPage`).
- **Window:** the app list stays underneath, so search and scroll survive.
  Done or esc goes back. The window's minimum width is now 720 (was 600)
  to fit the sidebar.

## Fixes from the 2.0 release test

From [V2-RELEASE-TEST.md](V2-RELEASE-TEST.md).

- **The shield and covers hide the app too.** With "Show the app's name and
  icon" off, the card said "This app is locked" but the full-screen shield
  behind it said "Calculator is locked" with Calculator's icon, and so did
  the covers over a window that won't hide. All three now follow the
  setting: "This app is locked" with Fortify's icon
  (`ShieldView.identity`, [LockShield.swift](../Sources/AppLock/Services/LockShield.swift),
  [LockGuard.swift](../Sources/AppLock/Services/LockGuard.swift)).
- **Menu bar: app icons really show.** macOS 27 draws no
  `NSMenuItem.image` in the status item menu, not even an SF Symbol (tried
  six kinds of image). An image inside the title, as a text attachment, is
  drawn, so the icon goes there; `title` stays plain for VoiceOver
  ([AppDelegate.swift](../Sources/AppLock/AppDelegate.swift)).
- **"What's sent" opens in the app.** It linked to `docs/TELEMETRY.md` on
  GitHub, a 404 until that file is on `main`. Both links (Settings →
  Privacy → View and the question in the app list) now open a sheet: what's
  never sent, and this Mac's next report exactly as it would be sent
  (`Telemetry.previewReport`). It works offline and always matches the
  version ([TelemetryPrompt.swift](../Sources/AppLock/Views/TelemetryPrompt.swift)).
- **Typing that missed the card.** Twice a PIN typed on a fresh card went
  nowhere until the card was clicked: AppKit reported the card as key while
  WindowServer sent the keys elsewhere, so no hint showed either. Now:
  - when activation finishes, the card is made key again;
  - plain typing that goes to another app while the locked app or Fortify
    is in front (seen by the global monitor already used for Esc×3, never
    read) takes focus back and shows "Click here, then type your PIN" at
    once, until a key reaches the card;
  - the card reads the typed character, falling back to the bare key.
  ([NotchPanelController.swift](../Sources/AppLock/Notch/NotchPanelController.swift))
- **No card nobody asked for.** Lock All and the away lock asked for the
  app in front straight away, so a card popped up while you were away. Now
  both lock like the lock shortcut: the app in front is put away and you're
  back in the app before it, the others hide, and nothing asks until an app
  is opened (`lockEveryUnlockedApp`,
  [AppMonitor.swift](../Sources/AppLock/Services/AppMonitor.swift)).
- **A quit asked for while locked is called off** by choosing Open or
  Settings… afterwards. Before, ⌘Q while locked, then Settings… from the
  menu bar, then unlocking quit Fortify.
- **Forced text that can't be read is called out.** Text color Light or
  Dark with too little contrast on the colour or (dimmed) picture, under
  3:1, shows "Hard to read on this background. Choose Auto." under Text
  color. The Background hint only promises readable text with Auto
  (`LockCard.isHardToRead`, [SettingsView.swift](../Sources/AppLock/Views/SettingsView.swift)).
- **A shield that isn't drawn is remade.** In one process the shield was
  never put on screen though the log said "Shield up". Each time it goes
  up, it's checked 0.3s later; not drawn (and the screen not locked), its
  windows are made again, up to three times. A fade-out still running no
  longer overrides showing it again.
- **Tests:** 2 more in [LockCardTests.swift](../Tests/PresencePolicyTests/LockCardTests.swift).
  101 tests pass; Release build signed.

## Fixes from 2.0 testing

- **Menu bar: app icons next to "Lock ‹App›".** The menu was given a resized
  copy of `NSRunningApplication.icon`, an IconServices image of 32 lazily
  drawn reps up to 2048px (~54MB archived). It drew nothing in the status
  item menu on macOS 27. The icon is now rendered to plain 16pt bitmaps (1x,
  2x) first, falling back to the bundle's icon from `NSWorkspace`
  ([AppDelegate.swift](../Sources/AppLock/AppDelegate.swift)).
- **Lock shortcut notification: permission is asked.** It was only asked
  when the shortcut was pressed, with Fortify in the background right after
  putting the app away. macOS answered with an error and no prompt, and the
  error was dropped. Now the app list asks once, with Fortify in front and
  onboarding done (only if a lock shortcut is set). The shortcut checks the
  status first; denied stays silent and is logged once per launch. A failed
  request logs its error domain and code
  ([LockNotifier.swift](../Sources/AppLock/Services/LockNotifier.swift),
  [AppListView.swift](../Sources/AppLock/Views/AppListView.swift)).
- **Hiding an app that's still launching.** The guard tried to hide
  Calculator 180ms after it was spawned. Its Accessibility server wasn't up
  (-25204, cannot complete) and `hide()` refuses an app that hasn't finished
  launching. That logged two errors and marked it "refused", which also hid
  any later real refusal from the log. Now a failure while launching is
  logged at debug level only and isn't counted as a refusal. The guard
  retries four times a second under the shield as before. A launched but
  busy app gets one 50ms retry. A real refusal is one line with the AX error
  ([AppHider.swift](../Sources/AppLock/Services/AppHider.swift),
  [LockGuard.swift](../Sources/AppLock/Services/LockGuard.swift)).
- **"1 apps protected" for VoiceOver.** The badge's label didn't follow the
  singular the text used. `Plural.count` now spells every count: the
  protected badge (text and label), the category header label, the bulk
  lock title and the lockout message
  ([Plural.swift](../Sources/AppLock/Services/Plural.swift)).
- **Tests:** 3 in [PluralTests.swift](../Tests/PresencePolicyTests/PluralTests.swift).
  99 tests pass; the app builds (unsigned compile check).

---

## Lock card readability

### For users

- **Settings → Lock card → Dim picture** (shown with a picture background):
  a slider from 0 to 80%, 45% to start. It darkens the picture so small text
  stays readable on bright, busy photos.
- **Settings → Lock card → Text color** (shown with a color or a picture):
  **Auto**, **Light** or **Dark**. Auto picks whichever reads better: on a
  color as before, on a picture from how bright the dimmed picture is.
- The message, "Forgot PIN?", the footer, the esc badge and the empty PIN
  dots now take the text color, a little fainter, instead of a fixed grey.
  They no longer fade out on dark pictures or on light colors such as the
  yellow swatch.
- A 60-character message now wraps to two lines instead of being cut off.
- The Settings preview shows all of this as you change it.

### How it works

- **Rules** ([LockCard.swift](../Sources/AppLock/Services/LockCard.swift)):
  `TextStyle` (auto, light, dark); `imageDimRange` (0–0.8),
  `defaultImageDim` (0.45) and `clampedImageDim(_:)`; `dimmed(_:by:)` (a
  color under the black layer); `usesLightText(style:background:pictureColor:imageDim:)`
  (nil on Default, which still follows light and dark mode).
- **Picture** ([CardBackgroundImage.swift](../Sources/AppLock/Services/CardBackgroundImage.swift)):
  `averageColor(of:aspect:)` averages the part of the picture the card
  shows, drawn at 12 × 12. It remembers the last picture, so it doesn't run
  on every redraw.
- **Store** ([LockStore.swift](../Sources/AppLock/Services/LockStore.swift)):
  `cardImageDim` (key `cardImageDim`, default 0.45, kept in range) and
  `cardTextStyle` (key `cardTextStyle`, default `auto`).
  `savedCardImageDim` and `savedCardTextStyle` read them without a store.
- **Card** ([NotchLockView.swift](../Sources/AppLock/Notch/NotchLockView.swift),
  [NotchPanelController.swift](../Sources/AppLock/Notch/NotchPanelController.swift)):
  a picture gets a black layer at the dim value, then a scrim (stronger at
  the top and bottom, where the text sits) in the opposite of the text color.
  Text on a picture also gets a soft halo. Secondary text is the text color
  at 72%, empty dots at 24%. `present` takes `imageDim` and `textStyle`; by
  default they're read from the saved settings.
- **Settings** ([SettingsView.swift](../Sources/AppLock/Views/SettingsView.swift),
  [CardBackgroundPicker.swift](../Sources/AppLock/Views/CardBackgroundPicker.swift)):
  the two new rows. `LockCardPreview` takes the dim and the text color.
  `Keycap` ([Components.swift](../Sources/AppLock/Views/Components.swift))
  can take its colors.

### Tests

- 8 new in [LockCardTests.swift](../Tests/PresencePolicyTests/LockCardTests.swift)
  (`LockCardReadabilityTests`): keeping the dim in range, dimming a color,
  Default following the appearance, Auto on colors as before, Light and Dark
  forcing the text, Auto on bright and dark pictures at low and high dim, text
  style storage, a full message keeping its characters.
- 99 tests pass; the app builds (unsigned compile check).

---

## Step 11: Anonymous usage reports (opt-in)

### For users

- **A one-time question** at the top of the app list: "Help make Fortify
  better?" with **Share Anonymous Usage** and **No Thanks**. Nothing is
  counted or sent unless you say yes. It doesn't come back once answered.
- **Settings → Privacy** (new section): **Share anonymous usage** switch and
  a link to [what's sent](TELEMETRY.md).
- Reports never include which apps are locked, app names, your name, your
  PIN (or its length), the card message or shortcut keys.
- README's privacy section now says Fortify connects only when you choose to
  share, instead of "never connects".

### How it works

- **Report** ([TelemetryReport.swift](../Sources/AppLock/Services/TelemetryReport.swift)):
  the JSON shape, plus `TelemetrySchedule` (UTC day, once-a-day rule, keeping
  counts made while a report was in flight).
- **Service** ([Telemetry.swift](../Sources/AppLock/Services/Telemetry.swift)):
  consent (`telemetry.enabled`, `telemetry.answered`), a random install ID
  made on yes and deleted on no, counters in `telemetry.counters`, an
  hourly check that sends at most one report per UTC day through an
  ephemeral `URLSession` (no cookies or cache). Failed sends keep their
  counts and retry later. Previews and screenshot renders never count.
- **Endpoint:** `Telemetry.productionEndpoint`, nil until the Worker is
  deployed (nothing is sent). Debug builds use `FORTIFY_TELEMETRY_URL`, or
  only log the report.
- **Counted:** lock card shown; unlocks by Touch ID / PIN on the card and
  in Fortify's window; Touch ID failures; wrong PINs; PIN reset / change;
  Lock app and Lock All shortcuts; menu bar Lock All / lock one app; apps
  locked / unlocked; bulk lock / unlock.
- **Server** ([telemetry/](../telemetry)): a Cloudflare Worker with D1.
  Validates the exact shape (anything else is a 400), rate-limits by IP in
  memory, stores no request details, keeps one row per install, day and
  kind (a same-day resend replaces it), and deletes rows after 400 days.

### Tests

- 4 in [TelemetryReportTests.swift](../Tests/PresencePolicyTests/TelemetryReportTests.swift):
  UTC days, one report per day, counts kept across a send, JSON encoding.
- Worker checked locally with `wrangler dev`: valid reports stored (204),
  bad arch / install ID / free text rejected (400), same-day resend
  replaces, a report encoded by the app's own `TelemetryReport` accepted.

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
