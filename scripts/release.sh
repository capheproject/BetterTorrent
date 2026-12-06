#!/usr/bin/env bash
# Builds BetterTorrent.app and publishes it as a GitHub release.
#   scripts/release.sh            uses the version in Resources/Info.plist (tag v<version>)
#   NOTES=notes.md scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
ZIP="build/BetterTorrent-$VERSION-macos-arm64.zip"

scripts/build-app.sh --no-install
build/BetterTorrent.app/Contents/MacOS/BetterTorrent --smoke-test
build/BetterTorrent.app/Contents/MacOS/BetterTorrent --ui-test
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent build/BetterTorrent.app "$ZIP"
shasum -a 256 "$ZIP"

if [ -n "${NOTES:-}" ]; then NOTE_ARGS=(--notes-file "$NOTES"); else NOTE_ARGS=(--generate-notes); fi
gh release create "$TAG" "$ZIP" --title "BetterTorrent $VERSION" "${NOTE_ARGS[@]}"
