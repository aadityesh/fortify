#!/usr/bin/env bash
# One-time: makes the release key that signs Fortify's updates, and puts its
# public half in Resources/Info.plist, where every copy of Fortify reads it.
#
# The private key is created in your login Keychain (account "fortify") and
# never leaves it; make-dmg.sh signs each release with it. Keychain may ask to
# allow access: allow it. Running this again keeps the existing key.
#
# Back the key up somewhere safe (a password manager). Without it, no update can
# reach people already on Fortify:
#   <bin>/generate_keys --account fortify -x fortify-release-key.txt
#   (store the file safely, then delete it)
#
# Usage: ./scripts/setup-updates.sh
set -euo pipefail
cd "$(dirname "$0")/.."

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/FortifyAppLock-scripts"
BIN="$DERIVED/SourcePackages/artifacts/sparkle/Sparkle/bin"
ACCOUNT="${SPARKLE_ACCOUNT:-fortify}"

if [[ ! -x "$BIN/generate_keys" ]]; then
    echo "Fetching Sparkle…" >&2
    xcodebuild -project AppLock.xcodeproj -scheme AppLock -derivedDataPath "$DERIVED" \
        -resolvePackageDependencies -quiet >&2
fi

# Creates the key if there's none; otherwise reuses it.
"$BIN/generate_keys" --account "$ACCOUNT" >/dev/null
KEY="$("$BIN/generate_keys" --account "$ACCOUNT" -p)"
/usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $KEY" Resources/Info.plist

echo "Public key set in Resources/Info.plist: $KEY"
echo "Now back up the private key (see the top of this script), then build as usual."
