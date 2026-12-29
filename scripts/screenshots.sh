#!/usr/bin/env bash
# Renders the listing screenshots (2880 × 1800) into Assets/, which is not in git.
# Builds a Debug copy under its own bundle ID, so your real settings, PIN and
# locked apps are never touched; that copy's settings are deleted afterwards.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.aadi.applock.screenshots"
# Outside the repo, like build.sh: iCloud-synced folders break code signing.
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/FortifyAppLock-screenshots"
OUT="${1:-Assets}"

echo "Building…" >&2
xcodebuild -project AppLock.xcodeproj -scheme AppLock -configuration Debug \
    -derivedDataPath "$DERIVED" \
    PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
    CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
    build -quiet

mkdir -p "$OUT"
"$DERIVED/Build/Products/Debug/Fortify App Lock.app/Contents/MacOS/Fortify App Lock" \
    --render-screenshots "$(cd "$OUT" && pwd)"
defaults delete "$BUNDLE_ID" 2>/dev/null || true
