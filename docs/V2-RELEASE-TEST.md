# Fortify 2.0: release test

The last check before 2.0 ships. It covers every change in
[V2-CHANGELOG.md](V2-CHANGELOG.md), a security pass, and screenshots in light
and dark for the listing.

- **Build:** `release/dev` working tree, Release, signed (Team 5494HHN368).
- **How:** in the installed app, driven by scripted mouse and keys, read
  through the Accessibility tree, screenshots and Fortify's log
  (`log show --predicate 'subsystem == "com.aadi.applock"'`).
- **Marks:** ✅ works · ❌ broken · ⚠️ works with a caveat · ⏭️ not testable
  this way (check by hand) · ⏳ not run yet.

## A. Build and install

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| A1 | Unit tests | `swift test` passes | ✅ 99 tests, 0 failures |
| A2 | Release build | `scripts/build.sh` exits 0, no warnings in changed files | ✅ exit 0 |
| A3 | Signature | Developer ID, Team 5494HHN368, hardened runtime | ✅ Developer ID (5494HHN368), hardened runtime, no entitlements. Not notarized: make-dmg.sh does that |
| A4 | Upgrade install | Settings, PIN and protected apps carry over | ✅ PIN, protected apps and card settings kept |

## B. Onboarding (fresh profile)

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| B1 | Name step | Asks your name; skippable | ⏭️ not re-run this round (needs a fresh profile); seen in the fresh-install run earlier today and in renders 20-onboarding-name |
| B2 | PIN step | 4 digits / 6 digits / Letters & numbers; confirm step | ⏭️ as B1; PIN step rendered in 21-onboarding-pin. The three PIN kinds checked in Change PIN (I6) |
| B3 | Permissions step | Asks for Accessibility; continues once allowed | ⏭️ as B1 |
| B4 | Usage question | "Help make Fortify better?" once; No Thanks hides it for good | ⏭️ as B1; telemetry.answered = 1 on this Mac, so the question no longer shows |
| B5 | Greeting | "Good morning/afternoon/evening, ‹name›" | ✅ "Good evening, AJ" on the PIN screen and app list |

## C. Locking rules (steps 1–3)

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| C1 | Protect from the list | Right-click: Protect / Move to Category / Show in Finder; no Pause | ✅ Stop Protecting ‹App› / Move to Category / Show in Finder; no Pause |
| C2 | Open a protected app | Lock card at the notch; app hidden behind the shield | ✅ card in 67–83 ms after a cold launch; Calculator never visible in 6 frames |
| C3 | Unlock with PIN | Card closes, app usable | ✅ |
| C4 | Leave switch on | Hide / minimize / close the app → locks again | ✅ ⌘H relocks: "Relocked …: left the screen (hidden)"; reopening shows the card |
| C5 | Switching apps | Switching away and back doesn't lock | ✅ Calculator → Finder → Calculator: no card |
| C6 | Leave switch off | Hiding keeps it unlocked | ✅ switch off: "left the screen (hidden); stays unlocked"; switched back on |
| C7 | Away menu | Never / 1 / 5 / 15 / 30 min / Custom… (1–1440) | ✅ Never / 1 / 5 / 15 / 30 / Custom…; Custom clamps 0 → 1 and 1441 → 1440 minutes |
| C8 | Away lock fires | After the away time with no input, apps and Fortify lock | ✅ at 1 min: "Away from the Mac for 63s: locking every app", Calculator hidden, Fortify window locked. ⚠️ the card then pops up for Calculator while you are away (code comment says no card until the app is opened) |
| C9 | App quits | Quitting an unlocked app locks it for next time | ✅ quit an unlocked Calculator, reopened → card |

## D. Shortcuts (step 4)

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| D1 | Lock app ⌃⌘L | Locks the app in front, back to the previous app | ✅ Calculator hidden, Finder back in front ("Relocked …: lock shortcut") |
| D2 | Lock all ⌃⇧⌘L | Locks every protected app and Fortify's window | ✅ "Lock All shortcut": Calculator hidden, Fortify window locked. ⚠️ also pops the card for the app that was in front |
| D3 | Same keys refused | "That's the Lock app shortcut. Choose another." | ✅ "That's the Lock app shortcut. Choose another." |
| D4 | Delete turns off | "Off. Click to choose one." | ✅ "Off. Click to choose one."; set back to ⌃⇧⌘L |
| D5 | Notification | "‹App› locked" banner after ⌃⌘L, or a logged reason if not allowed | ⚠️ no banner: logged "notifications aren't allowed" (Fortify is set to Denied on this Mac, see J2) |

## E. Menu bar (step 7)

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| E1 | Unlocked Now | Lists "Lock ‹App›" with the app's icon | ⚠️ listed, but **no app icon** (see J1) |
| E2 | Lock one app | Locks and hides just that app | ✅ "Relocked com.apple.calculator: menu bar", app hidden |
| E3 | Nothing unlocked | Section hidden | ✅ nothing unlocked → no "Unlocked Now" section |
| E4 | Lock All Apps Now | Shows ⌃⇧⌘L; locks everything | ✅ shows ⌃⇧⌘L |

## F. Lock card (step 8) and background

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| F1 | Hide name and icon | "This app is locked" + Fortify mark | ✅ card and preview say "This app is locked" with Fortify's mark. ❌ the full-screen shield behind still says "Calculator is locked" with its icon (see Found in this run) |
| F2 | Message | Up to 60 characters, wraps to two lines on the card | ✅ stops at 60 characters, wraps to two lines on the card and preview |
| F3 | Esc | Cancels; app stays hidden | ✅ closes the card; a just-launched app is quit |
| F4 | Swatches + any colour | Card and preview change; text flips light/dark | ✅ swatch changes card and preview; picture kept while a colour is used. ⚠️ with Text color forced to Dark, the navy card is unreadable while the Background hint still says "Text turns light or dark to stay readable" |
| F5 | Picture | Choose / Change / Remove; saved copy in Application Support | ✅ saved copy at ~/Library/Application Support/com.aadi.applock/LockCardBackground.jpg; Choose/Remove not clicked (would delete your picture) |
| F6 | Text color | Auto / Light / Dark change the card | ✅ Auto and Light give light text on navy, Dark gives dark text; row hidden for Standard |
| F7 | Dim picture | 0–80%, card darkens | ✅ slider shown only with a picture, reads 18% (not moved) |
| F8 | Readability | Dots, subtitle, Forgot PIN?, footer readable on yellow and on pictures | ⚠️ your setting (Dark text, 18% dim) on your picture: subtitle, Forgot PIN?, footer and empty dots are hard to read. Auto would pick light text |

## G. Passcode and wrong PIN log (step 9)

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| G1 | Letters & numbers PIN | 6–12 characters; capitals don't matter | ⚠️ option and hint "6 to 12 letters and numbers. Capitals don't matter." shown; not set, to keep your PIN; covered by unit tests |
| G2 | Wrong PIN log | App + time, newest first, at most 20; Clear empties | ✅ app + time, newest first; Clear empties it and the sidebar badge goes |
| G3 | Sidebar badge | Touch ID & PIN shows the count | ✅ red 1 on Touch ID & PIN |
| G4 | Lockout | 5 wrong in a row → "Too many attempts · wait 2 seconds", doubling to 60 | ✅ 5 wrong → "Too many attempts · wait 2s", the right PIN typed during the wait is ignored, works after |

## H. Anonymous usage (step 11)

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| H1 | Privacy page | Switch + "What's sent" link | ⚠️ switch and "What's sent → View" shown, but View opens github.com/aadityesh/fortify/blob/main/docs/TELEMETRY.md: **404** until docs/TELEMETRY.md is pushed to main |
| H2 | Off means off | No counters, install ID deleted | ⏭️ not toggled (would wipe your counters); code removes install ID, counters and last-sent day on off |
| H3 | Payload | No app names, bundle IDs, name, PIN or message | ✅ code: counts, switches, fixed category names; never app names, bundle IDs, name, PIN, message or keys |
| H4 | Endpoint | Release build has none set: nothing leaves the Mac | ✅ `productionEndpoint = nil`: Release sends nothing. Decide before release whether 2.0 ships with telemetry live |

## I. Settings, laid out like System Settings

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| I1 | Opens in the window | Gear and ⌘, open it; sidebar left, page right | ✅ ⌘, opens it in the window |
| I2 | Every page | General, Touch ID & PIN, Locking, Shortcuts, Lock Card, Privacy | ✅ all six, light and dark |
| I3 | Header card | Icon, title and purpose per page | ✅ |
| I4 | Done / esc | Back to the list; search text kept | ✅ esc back to the list |
| I5 | Last page remembered | Reopens on the last page | ✅ reopened on Locking |
| I6 | Change PIN | Flow in the page; Cancel goes back | ✅ New PIN flow in the page (4 / 6 / Letters & numbers); Cancel goes back, PIN unchanged. Note: doesn't ask for the current PIN first |
| I7 | Locked window | ⌘, while locked shows the PIN screen, not Settings | ✅ ⌘, while locked shows the PIN screen |
| I8 | Minimum width | Window can't go below 720 | ✅ stops at 720 wide |

## J. Fixes from 2.0 testing

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| J1 | Menu icons | Icon next to "Lock ‹App›" | ❌ still no icon next to "Lock Calculator" in the real menu |
| J2 | Notification permission | Asked once from the app list | ⏭️ Fortify is already set to Denied in Notifications on this Mac, so macOS won't ask again; check on a fresh Mac |
| J3 | Hide errors | No -25204 / "hide() refused" when a protected app launches | ✅ no -25204 / refused lines on a cold launch |
| J4 | Plurals | "1 app protected" for screen and VoiceOver | ✅ "3 apps protected" for screen and VoiceOver; singular covered by PluralTests |

## Found in this run

Blockers:

- ❌ **Hidden app name shows on the shield.** Confirmed on screen: with
  "Show the app's name and icon" off, the card says "This app is locked" but
  the full-screen shield says "Calculator is locked" with its icon.
  `LockShield.show(for:)` always uses `app.localizedName` and `app.icon`.
  Fix: pass `cardShowsApp` and show "This app is locked" with Fortify's mark.
- ❌ **Menu bar icon (J1)** still missing next to "Lock ‹App›".
- ❌ **"What's sent" link 404s (H1)** until `docs/TELEMETRY.md` is on `main`.

Worth fixing:

- ⚠️ **Typing sometimes misses the card.** Twice the PIN typed into a fresh
  card went nowhere until the card was clicked, though Fortify was in front
  (card shown with `active=false`).
- ⚠️ **Lock All and the away lock pop the card** for the app that was in
  front, even though nobody opened it.
- ⚠️ **Pending quit survives.** ⌘Q while locked, then Settings… from the menu,
  then unlocking: Fortify quits.
- ⚠️ **Forced Dark text on a dark colour** is unreadable; the Background hint
  still promises readable text.
- ⚠️ **Shield drawing (S2)** failed in one process, worked after relaunch.

## S. Security

Threat model: someone using your Mac while it's unlocked (a family member,
a coworker at your desk). Fortify is not a defence against malware or a
person with your macOS password.

| # | Check | Expected | Result |
| --- | --- | --- | --- |
| S1 | PIN storage | Salted PBKDF2-SHA256, 250,000 rounds, constant-time compare; no plain PIN anywhere | ✅ code: PBKDF2-SHA256, 250,000 rounds, 16-byte random salt, constant-time compare; old SHA-256 hashes upgraded on unlock |
| S2 | Locked app content | Hidden behind the shield while the card shows; not visible in a screenshot | ⚠️ app always hidden. In the first Fortify process the shield was never drawn (6 frames); after a relaunch it draws every time ("Calculator is locked · Unlock it above"). Intermittent: worth a look |
| S3 | Keys while locked | Typing on the card never reaches the locked app | ✅ typed the PIN on the card; Calculator showed 0 after unlocking. Card keys use a local monitor that swallows them; only Esc×3 is watched globally |
| S4 | Other ways in | Dock, ⌘-Tab, `open -a`, AppleScript `activate` all bring up the card | ✅ `open -a` and AppleScript `activate` both bring up the card (40–74 ms); Dock and ⌘-Tab not driven |
| S5 | Quit needs the PIN | ⌘Q / menu Quit while locked asks for the PIN first | ✅ ⌘Q while locked: "Unlock to quit Fortify". ⚠️ the pending quit stays armed even after choosing Settings from the menu; unlocking then quits |
| S6 | Settings need the PIN | ⌘, and the menu bar can't open Settings while locked | ✅ ⌘, and the menu bar Settings… both show the PIN screen |
| S7 | Menu bar can't unlock | It only locks; "Open Fortify" asks for the PIN | ✅ locked menu shows only Open / Lock All / Settings / Quit; each goes through the PIN |
| S8 | Brute force | Lockout after 5 wrong; wrong PINs logged | ✅ see G4; each wrong PIN logged with app and time (G2) |
| S9 | Force quit | Known limit: killing Fortify ends protection | ⚠️ confirmed known limit: with Fortify quit, Calculator opened normally |
| S10 | Settings files | Known limit: a person with Terminal can edit Fortify's settings | ⚠️ known limit (not exercised): settings live in UserDefaults; the PIN is only stored as a PBKDF2 hash |
| S11 | Already running | A protected app open before Fortify starts is locked | ✅ Calculator on screen before Fortify started was hidden at launch |
| S12 | Telemetry | See H3–H4 | ✅ see H3–H4 |
| S13 | Code signing | Hardened runtime, no extra entitlements | ✅ |

## M. Screenshots for the listing

Renders (demo apps, 2880×1800) in `Assets/marketing-v2/light` and `dark`;
real-app captures in `Assets/marketing-v2/real/light` and `real/dark`. All
not in git. Don't use render `07-lock-card-private` (shows the shield leak)
or the real Lock Card settings page (your own picture).

| # | Shot | Light | Dark |
| --- | --- | --- | --- |
| M1 | App list, grid | ✅ real | ✅ real |
| M2 | App list, cards | ✅ real | ✅ real |
| M3 | App list, list | ✅ real | ✅ real |
| M4 | PIN screen | ✅ real `pin-screen` | ✅ real `pin-screen` |
| M5 | Lock card on an app | ✅ real `lock-card-standard` | ✅ real `lock-card-standard`, `lock-card-screen` |
| M6 | Lock card with a colour / picture | ✅ render 06 | ✅ real `lock-card` (navy), render 06 |
| M7–M12 | Each Settings page | ✅ real | ✅ real |
| M13 | Menu bar menu | ✅ render 04 | ✅ real `menu-bar`, render 04 |
