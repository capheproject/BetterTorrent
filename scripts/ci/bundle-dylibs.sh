#!/usr/bin/env bash
# Makes the engine self-contained: copies every non-system library it needs (Qt frameworks,
# ICU, …) into <dist>/lib, rewrites all references to @rpath/<name>, and sets rpaths so the
# binary and its plugins find them inside the bundle.
#
# Usage: bundle-dylibs.sh <dist> <search dir>...
set -euo pipefail
DIST="$1"; shift
SEARCH=("$@")
LIB="$DIST/lib"
mkdir -p "$LIB"
QUEUE=()

is_system() { [[ "$1" == /usr/lib/* || "$1" == /System/* ]]; }

resolve() {
  local dep="$1" rel base d f
  base="$(basename "$dep")"
  if [[ -f "$LIB/$base" ]]; then echo "$LIB/$base"; return; fi       # already bundled
  if [[ "$dep" == /* && -f "$dep" ]]; then echo "$dep"; return; fi
  rel="${dep#@rpath/}"; rel="${rel#@loader_path/}"; rel="${rel#@executable_path/}"
  for d in "${SEARCH[@]}"; do
    if [[ -f "$d/$rel" ]]; then echo "$d/$rel"; return; fi
  done
  for d in "${SEARCH[@]}"; do
    if [[ -f "$d/$base" ]]; then echo "$d/$base"; return; fi
  done
  for f in "$(brew --prefix)"/opt/*/lib/"$base"; do                     # any Homebrew package
    if [[ -f "$f" ]]; then echo "$f"; return; fi
  done
  return 1
}

fix() {
  local file="$1" rpath="$2" self dep real base rp
  chmod u+w "$file"
  self="$(otool -D "$file" | tail -n +2 | head -1)"
  for dep in $(otool -L "$file" | tail -n +2 | awk '{print $1}'); do
    [[ "$dep" == "$self" ]] && continue
    is_system "$dep" && continue
    base="$(basename "$dep")"
    if [[ "$dep" == "@rpath/$base" && -f "$LIB/$base" ]]; then continue; fi
    real="$(resolve "$dep")" || { echo "ERROR: cannot resolve $dep (needed by $file)"; exit 1; }
    base="$(basename "$real")"
    if [[ "$real" != "$LIB/$base" ]]; then
      cp -L "$real" "$LIB/$base"
      chmod u+w "$LIB/$base"
      install_name_tool -id "@rpath/$base" "$LIB/$base" 2>/dev/null
      QUEUE+=("$LIB/$base")
      echo "  + $base"
    fi
    install_name_tool -change "$dep" "@rpath/$base" "$file" 2>/dev/null
  done
  for rp in $(otool -l "$file" | awk '/cmd LC_RPATH/ { getline; getline; print $2 }'); do
    install_name_tool -delete_rpath "$rp" "$file" 2>/dev/null
  done
  install_name_tool -add_rpath "$rpath" "$file" 2>/dev/null
}

echo "Bundling libraries into $LIB"
fix "$DIST/bin/qbittorrent-nox" "@executable_path/../lib"
for plugin in "$DIST"/plugins/*/*.dylib; do
  if [[ -f "$plugin" ]]; then fix "$plugin" "@loader_path/../../lib"; fi
done
while ((${#QUEUE[@]})); do
  next="${QUEUE[0]}"
  QUEUE=("${QUEUE[@]:1}")
  fix "$next" "@loader_path"
done
