# Updates

Fortify updates itself with [Sparkle](https://sparkle-project.org) (free, MIT).
This page covers how it works and how to ship a release.

## How it works

- **Checking.** Once a day, Fortify downloads `appcast.xml` from the latest
  GitHub release:
  `https://github.com/aadityesh/fortify/releases/latest/download/appcast.xml`.
  - Nothing about the Mac is sent (system profiling is off).
  - Settings → General → **Check for updates automatically** turns the daily
    check off.
- **When an update is found.**
  - No window pops up. A notice appears at the top of the app list, with
    **Later** and **Update**.
  - The menu bar menu shows **Update to Fortify X…**, and Settings shows a red
    badge in the sidebar.
  - **Update** opens Sparkle's window, with the notes and **Install**.
- **Installing.**
  - Sparkle downloads the DMG, checks it, replaces the app and restarts
    Fortify. Nothing installs without a click.
  - Restarting turns protection off for a moment. So if Fortify is locked when
    the restart would happen, it waits for Touch ID or the PIN.
- **After the update.** The next time the window is unlocked, **What's New**
  shows, then a page asking for support (getfortify.app/support). Each shows
  once per version.
  - A fresh install doesn't show it. Updating from 1.x does.

## Security

- **Appcast:** must be signed with the release key (`SURequireSignedFeed`). A
  changed or unsigned feed is ignored.
- **DMG:** must carry an EdDSA signature from the same key. It's checked before
  anything is unpacked (`SUVerifyUpdateBeforeExtraction`).
- **The new app:** must be signed by the same Developer ID as the running one.
- **Sparkle inside the app:** re-signed by `scripts/build.sh` with the app's
  identity, hardened runtime and timestamp. Its XPC services are removed,
  because Fortify isn't sandboxed and never uses them.
- **Builds without a release key in Info.plist:** never start the updater and
  show no update UI.

## One-time setup

1. Run `./scripts/setup-updates.sh`.
   - It creates the release key in your login Keychain (account `fortify`).
     Allow access if Keychain asks.
   - It writes the public key into `Resources/Info.plist`.
2. Commit `Resources/Info.plist`. The public key is meant to be public.
3. Back up the private key, for example in a password manager:
   ```
   ~/Library/Developer/Xcode/DerivedData/FortifyAppLock-scripts/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account fortify -x fortify-release-key.txt
   ```
   Store the file safely, then delete it.
   - **If the key is lost, no update can reach people already on Fortify.**
   - Never commit the key or put it in CI logs.

## Each release

1. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in the Xcode
   project. Sparkle compares `CURRENT_PROJECT_VERSION`, so it must always go up.
2. Write the release's notes in `Resources/WhatsNew.json`.
   - `version` must match `MARKETING_VERSION`. A unit test checks this.
   - The same file feeds the What's New screen and the update window.
3. Run `./scripts/make-dmg.sh`. It builds, notarizes, staples, signs the DMG
   with the release key, and writes a signed `build/appcast.xml`.
4. Create GitHub release `vX.Y.Z` with **both** files:
   `Fortify-App-Lock-X.Y.Z.dmg` and `appcast.xml`.
   - Publish it as the latest release, not a pre-release, or
     `releases/latest` won't point at it.
5. Within a day, every copy with automatic checks on shows the update.
   **Check for Updates…** in the app menu checks at once.

Don't edit `appcast.xml` after `make-dmg.sh` writes it: that breaks its
signature, and every copy of Fortify will ignore it.
