#!/usr/bin/env bash
# Builds a Release "Fortify App Lock" (see build.sh) and packs it into
# build/Fortify-App-Lock-<version>.dmg: the app next to an Applications shortcut,
# so installing is a drag. Prints the DMG's path and SHA-256.
#
# With a Developer ID build, the DMG is also notarized by Apple and the ticket
# stapled, so it opens without a Gatekeeper warning. That needs notarytool
# credentials saved once under NOTARY_PROFILE (default "fortify-notary"):
#   xcrun notarytool store-credentials fortify-notary --apple-id <email> --team-id <team>
#
# With the release key set up (scripts/setup-updates.sh), it also writes
# build/appcast.xml: the signed file Fortify checks for updates. Upload the DMG
# and appcast.xml to the GitHub release; see docs/UPDATES.md.
# Usage: ./scripts/make-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP_PATH="$(./scripts/build.sh)"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")"
DMG="build/Fortify-App-Lock-$VERSION.dmg"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

ditto --noextattr --norsrc "$APP_PATH" "$STAGING/Fortify App Lock.app"  # drop iCloud's Finder info
ln -s /Applications "$STAGING/Applications"

rm -f "$DMG"
hdiutil create -quiet -volname "Fortify App Lock" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG"

# Sign the image with the app's identity, unless the app is ad-hoc signed.
identity="$(codesign -dvv "$APP_PATH" 2>&1 | sed -n 's/^Authority=//p' | head -1)"
if [[ -n "$identity" ]]; then
    codesign --force --timestamp --sign "$identity" "$DMG"
fi

if [[ "$identity" == "Developer ID Application"* ]]; then
    echo "Notarizing (usually a few minutes)…" >&2
    profile="${NOTARY_PROFILE:-fortify-notary}"
    result="$(xcrun notarytool submit "$DMG" --keychain-profile "$profile" --wait)"
    echo "$result" >&2
    if ! grep -q "status: Accepted" <<<"$result"; then
        # notarytool exits 0 even when Apple rejects the image; show why.
        id="$(sed -n 's/^ *id: //p' <<<"$result" | head -1)"
        xcrun notarytool log "$id" --keychain-profile "$profile" >&2
        echo "Notarization failed." >&2
        exit 1
    fi
    xcrun stapler staple "$DMG" >&2
    spctl --assess --type open --context context:primary-signature -v "$DMG" >&2
fi

# Sparkle: sign the finished (stapled) DMG with the release key, then write
# and sign the appcast. Both signatures are checked by every copy of Fortify.
KEY="$(/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" "$APP_PATH/Contents/Info.plist" 2>/dev/null || true)"
if [[ -n "$KEY" ]]; then
    SPARKLE_BIN="$HOME/Library/Developer/Xcode/DerivedData/FortifyAppLock-scripts/SourcePackages/artifacts/sparkle/Sparkle/bin"
    ACCOUNT="${SPARKLE_ACCOUNT:-fortify}"
    BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP_PATH/Contents/Info.plist")"
    MIN_OS="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$APP_PATH/Contents/Info.plist")"
    URL="https://github.com/aadityesh/fortify/releases/download/v$VERSION/$(basename "$DMG")"
    # The key that signs must be the one the app trusts.
    if [[ "$("$SPARKLE_BIN/generate_keys" --account "$ACCOUNT" -p)" != "$KEY" ]]; then
        echo "The release key in your Keychain doesn't match SUPublicEDKey in Info.plist." >&2
        exit 1
    fi
    enclosure="$("$SPARKLE_BIN/sign_update" --account "$ACCOUNT" "$DMG")"
    swift scripts/make_appcast.swift "$VERSION" "$BUILD" "$MIN_OS" "$URL" "$enclosure" Resources/WhatsNew.json > build/appcast.xml
    "$SPARKLE_BIN/sign_update" --account "$ACCOUNT" build/appcast.xml >&2
    echo "Appcast: build/appcast.xml (attach it and the DMG to release v$VERSION)" >&2
else
    echo "No release key in Info.plist: no appcast written. Run scripts/setup-updates.sh once." >&2
fi

echo "$DMG"
shasum -a 256 "$DMG"
