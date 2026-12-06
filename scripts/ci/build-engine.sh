#!/usr/bin/env bash
# Builds a self-contained headless qBittorrent engine (qbittorrent-nox) for Apple Silicon.
# Runs on GitHub Actions (see .github/workflows/engine.yml); also works on any Mac with Homebrew.
#
# Output: engine/dist/{bin,lib,plugins,licenses} and engine/qbittorrent-nox-<tag>-macos-arm64.tar.gz
#   - libtorrent and OpenSSL are linked statically
#   - Qt is copied into lib/ and every path is rewritten to be relative, so nothing
#     outside the bundle (Homebrew included) is needed at runtime
set -euo pipefail
cd "$(dirname "$0")/../.."

QBT_TAG="${QBT_TAG:-$(cat ENGINE_VERSION)}"
LT_TAG="${LT_TAG:-v2.0.11}"
ROOT="$PWD/engine"
DIST="$ROOT/dist"
export MACOSX_DEPLOYMENT_TARGET=15.0

brew install cmake ninja boost openssl@3 dylibbundler qt
QT="$(brew --prefix qt)"
SSL="$(brew --prefix openssl@3)"
QT_PLUGINS="$("$QT/bin/qtpaths" --query QT_INSTALL_PLUGINS 2>/dev/null || echo "$QT/share/qt/plugins")"

# --- libtorrent (static) ---
if [ ! -d "$ROOT/libtorrent" ]; then
  git clone --depth 1 --branch "$LT_TAG" --recurse-submodules --shallow-submodules \
    https://github.com/arvidn/libtorrent.git "$ROOT/libtorrent"
fi
cmake -S "$ROOT/libtorrent" -B "$ROOT/lt-build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_CXX_STANDARD=20 \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DOPENSSL_ROOT_DIR="$SSL" -DOPENSSL_USE_STATIC_LIBS=TRUE \
  -DCMAKE_INSTALL_PREFIX="$ROOT/prefix"
cmake --build "$ROOT/lt-build"
cmake --install "$ROOT/lt-build"

# --- qBittorrent, headless ---
if [ ! -d "$ROOT/qbittorrent" ]; then
  git clone --depth 1 --branch "$QBT_TAG" https://github.com/qbittorrent/qBittorrent.git "$ROOT/qbittorrent"
fi
cmake -S "$ROOT/qbittorrent" -B "$ROOT/qbt-build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DGUI=OFF -DSTACKTRACE=OFF \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_PREFIX_PATH="$ROOT/prefix;$QT;$SSL" \
  -DOPENSSL_ROOT_DIR="$SSL" -DOPENSSL_USE_STATIC_LIBS=TRUE
cmake --build "$ROOT/qbt-build"

# --- package ---
rm -rf "$DIST"
mkdir -p "$DIST/bin" "$DIST/lib" "$DIST/plugins/tls" "$DIST/plugins/sqldrivers" "$DIST/licenses"
BIN="$(find "$ROOT/qbt-build" -type f -name qbittorrent-nox -perm -u+x | head -1)"
[ -n "$BIN" ] || { echo "qbittorrent-nox binary not found"; exit 1; }
cp "$BIN" "$DIST/bin/qbittorrent-nox"

dylibbundler -of -b -cd -x "$DIST/bin/qbittorrent-nox" -d "$DIST/lib" -p @executable_path/../lib -s "$QT/lib" -s "$(brew --prefix)/lib"
for p in tls/libqsecuretransportbackend.dylib tls/libqcertonlybackend.dylib sqldrivers/libqsqlite.dylib; do
  if [ -f "$QT_PLUGINS/$p" ]; then
    cp "$QT_PLUGINS/$p" "$DIST/plugins/$p"
    chmod u+w "$DIST/plugins/$p"
    dylibbundler -of -b -cd -x "$DIST/plugins/$p" -d "$DIST/lib" -p @loader_path/../../lib -s "$QT/lib" -s "$(brew --prefix)/lib"
  fi
done

# Every binary must be re-signed after its load paths were rewritten.
find "$DIST" -type f \( -perm -u+x -o -name '*.dylib' -o -path '*/lib/*' \) -exec codesign --force --sign - {} \;

# Nothing may point outside the bundle.
if find "$DIST" -type f \( -perm -u+x -o -path '*/lib/*' -o -name '*.dylib' \) -exec otool -L {} \; | grep -E '/opt/homebrew|/usr/local'; then
  echo "ERROR: engine still references Homebrew libraries"; exit 1
fi

# Licences and source pointers (GPL compliance).
cp "$ROOT/qbittorrent/COPYING" "$DIST/licenses/qBittorrent-COPYING.txt"
cp "$ROOT/libtorrent/LICENSE" "$DIST/licenses/libtorrent-LICENSE.txt"
cp "$QT/LICENSES/LGPL-3.0-only.txt" "$DIST/licenses/Qt-LGPL-3.0.txt" 2>/dev/null || true
cat > "$DIST/licenses/SOURCES.txt" <<SRC
qBittorrent $QBT_TAG  https://github.com/qbittorrent/qBittorrent/tree/$QBT_TAG
libtorrent  $LT_TAG   https://github.com/arvidn/libtorrent/tree/$LT_TAG
Qt          $("$QT/bin/qtpaths" --qt-version 2>/dev/null || echo unknown)  https://download.qt.io/official_releases/qt/
OpenSSL     $(brew list --versions openssl@3 | awk '{print $2}')  https://github.com/openssl/openssl
SRC

# --- self-test: start the engine and ask it for its version ---
PROFILE="$(mktemp -d)"
"$DIST/bin/qbittorrent-nox" --profile="$PROFILE" --webui-port=18080 --confirm-legal-notice > "$PROFILE/log.txt" 2>&1 &
PID=$!
for _ in $(seq 1 40); do
  curl -s -o /dev/null http://127.0.0.1:18080/api/v2/app/version && break
  sleep 0.5
done
CODE="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18080/api/v2/app/version || true)"
kill "$PID" || true
echo "Engine answered HTTP $CODE"
[ "$CODE" = "403" ] || [ "$CODE" = "200" ] || { cat "$PROFILE/log.txt"; exit 1; }

TARBALL="$ROOT/qbittorrent-nox-$QBT_TAG-macos-arm64.tar.gz"
tar -C "$DIST" -czf "$TARBALL" .
du -sh "$DIST" "$TARBALL"
