#!/usr/bin/env bash
# Builds BetterTorrent.app (Apple Silicon) and installs it to /Applications.
#
#   scripts/build-app.sh             release build, installed to /Applications
#   scripts/build-app.sh --no-install   leave it in ./build only
#   scripts/build-app.sh --debug        debug build
#
# The engine comes from this repo's GitHub release "engine-<ENGINE_VERSION>", built in the
# cloud by .github/workflows/engine.yml. A local engine/dist (scripts/ci/build-engine.sh) wins.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
INSTALL=1
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG=debug ;;
    --no-install) INSTALL=0 ;;
    *) echo "unknown option: $arg"; exit 2 ;;
  esac
done

# --- engine ---
ENGINE_VERSION="$(cat ENGINE_VERSION)"
if [ ! -x engine/dist/bin/qbittorrent-nox ]; then
  echo "Downloading engine $ENGINE_VERSION…"
  mkdir -p engine/download engine/dist
  gh release download "engine-$ENGINE_VERSION" --pattern '*-macos-arm64.tar.gz' --dir engine/download --clobber \
    || { echo "No engine release found. Run the 'Build engine' workflow on GitHub first."; exit 1; }
  tar -xzf engine/download/qbittorrent-nox-"$ENGINE_VERSION"-macos-arm64.tar.gz -C engine/dist
fi

# --- app ---
swift build -c "$CONFIG" --arch arm64
BIN_DIR="$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)"

APP="build/BetterTorrent.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/BetterTorrent" "$APP/Contents/MacOS/BetterTorrent"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R engine/dist "$APP/Contents/Resources/engine"

# Ad-hoc signatures, inside out. (A public release uses a Developer ID and notarisation instead.)
find "$APP/Contents/Resources/engine" -type f \( -perm -u+x -o -name '*.dylib' -o -path '*/lib/*' \) \
  -exec codesign --force --sign - {} \; 2>/dev/null
codesign --force --sign - "$APP"
echo "Built $APP"

# --- install ---
if [ "$INSTALL" = 1 ]; then
  if pgrep -f '/BetterTorrent.app/Contents/MacOS/BetterTorrent' >/dev/null; then
    echo "Quitting the running BetterTorrent…"
    osascript -e 'tell application id "app.bettertorrent.BetterTorrent" to quit' || true
    for _ in $(seq 1 40); do
      pgrep -f '/BetterTorrent.app/Contents/MacOS/BetterTorrent' >/dev/null || break
      sleep 0.25
    done
  fi
  rm -rf /Applications/BetterTorrent.app
  ditto "$APP" /Applications/BetterTorrent.app
  echo "Installed /Applications/BetterTorrent.app"
fi
