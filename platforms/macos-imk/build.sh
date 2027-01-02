#!/bin/sh
# Build an InputMethodKit .app bundle for ime.mbt.
#
# Environment:
#   IME_MBT_ROOT             framework checkout (default: two levels above this script)
#   IME_MBT_PROJECT          project with ime.toml (default: $IME_MBT_ROOT)
#   IME_MBT_OUT              output directory (default: $IME_MBT_PROJECT/build/macos-imk)
#   IME_MBT_WORKER_COMMAND   overrides ime.toml worker_cmd for IMEWorkerCommand
set -eu

SRC_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DEFAULT_ROOT=$(CDPATH= cd -- "$SRC_DIR/../.." && pwd)
ROOT=${IME_MBT_ROOT:-$DEFAULT_ROOT}
PROJECT=${IME_MBT_PROJECT:-$ROOT}
OUT=${IME_MBT_OUT:-$PROJECT/build/macos-imk}
MOON_HOME=${MOON_HOME:-$HOME/.moon}

NAME="My IME"
BUNDLE_ID="com.example.inputmethod.MyIME"
VERSION="0.1.0"
LANGUAGE="ja"
WORKER_COMMAND=""
WORKER_COMMAND_FROM_ENV=0
if [ "${IME_MBT_WORKER_COMMAND+x}" = x ]; then
  WORKER_COMMAND=${IME_MBT_WORKER_COMMAND}
  WORKER_COMMAND_FROM_ENV=1
fi
if [ -f "$PROJECT/ime.toml" ]; then
  NAME=$(sed -n 's/^name *= *"\(.*\)".*/\1/p' "$PROJECT/ime.toml" | head -n 1)
  BUNDLE_ID=$(sed -n 's/^bundle_id *= *"\(.*\)".*/\1/p' "$PROJECT/ime.toml" | head -n 1)
  VERSION=$(sed -n 's/^version *= *"\(.*\)".*/\1/p' "$PROJECT/ime.toml" | head -n 1)
  LANGUAGE=$(sed -n 's/^language *= *"\(.*\)".*/\1/p' "$PROJECT/ime.toml" | head -n 1)
  if [ "$WORKER_COMMAND_FROM_ENV" = 0 ]; then
    WORKER_COMMAND=$(sed -n 's/^worker_cmd *= *"\(.*\)".*/\1/p' "$PROJECT/ime.toml" | head -n 1)
  fi
fi
[ -n "$NAME" ] || NAME="My IME"
[ -n "$BUNDLE_ID" ] || BUNDLE_ID="com.example.inputmethod.MyIME"
[ -n "$VERSION" ] || VERSION="0.1.0"
[ -n "$LANGUAGE" ] || LANGUAGE="ja"
[ -n "$WORKER_COMMAND" ] || WORKER_COMMAND=""
CONNECTION="$BUNDLE_ID.Connection"

FFI_ARCHIVE=""
PROJECT_MODULE=""
if [ -f "$PROJECT/moon.mod" ]; then
  PROJECT_MODULE=$(sed -n 's/^name *= *"\(.*\)".*/\1/p' "$PROJECT/moon.mod" | head -n 1)
fi
for candidate in \
  "$PROJECT/_build/native/release/build/$PROJECT_MODULE/ffi/ffi.a" \
  "$PROJECT/_build/native/release/build/ffi/ffi.a" \
  "$PROJECT/_build/native/release/build/f4ah6o/ime/ffi/ffi.a" \
  "$ROOT/_build/native/release/build/ffi/ffi.a"; do
  if [ -f "$candidate" ]; then FFI_ARCHIVE="$candidate"; break; fi
done
if [ -z "$FFI_ARCHIVE" ]; then
  echo "ime.mbt: building framework release archive"
  (cd "$ROOT" && moon build --target native --release)
  FFI_ARCHIVE="$ROOT/_build/native/release/build/ffi/ffi.a"
fi

# The ffi.a archive already bundles the MoonBit runtime objects; linking a
# second copy of runtime-*.o would produce duplicate symbols on Linux ld.

BUILD="$OUT/build"
APP="$OUT/$NAME.app"
mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Escape XML metacharacters first, then escape characters that are special in
# a sed replacement (\, & and the | delimiter).
xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}
sed_escape() {
  printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'
}
sed_name=$(sed_escape "$(xml_escape "$NAME")")
sed_bundle=$(sed_escape "$(xml_escape "$BUNDLE_ID")")
sed_version=$(sed_escape "$(xml_escape "$VERSION")")
sed_language=$(sed_escape "$(xml_escape "$LANGUAGE")")
sed_connection=$(sed_escape "$(xml_escape "$CONNECTION")")
sed_worker=$(sed_escape "$(xml_escape "$WORKER_COMMAND")")

sed \
  -e "s|@NAME@|$sed_name|g" \
  -e "s|@BUNDLE_ID@|$sed_bundle|g" \
  -e "s|@VERSION@|$sed_version|g" \
  -e "s|@LANGUAGE@|$sed_language|g" \
  -e "s|@CONNECTION@|$sed_connection|g" \
  -e "s|@WORKER_COMMAND@|$sed_worker|g" \
  "$SRC_DIR/Info.plist.in" > "$APP/Contents/Info.plist"

# Project-local native extensions: native/macos/*.swift and native/*.c in the
# project root are compiled and linked into the bundle. Lists are newline
# separated so paths with spaces survive.
PROJECT_SWIFT_LIST="$BUILD/project_swift_sources.txt"
PROJECT_OBJECT_LIST="$BUILD/project_native_objects.txt"
: > "$PROJECT_SWIFT_LIST"
: > "$PROJECT_OBJECT_LIST"
if [ -d "$PROJECT/native/macos" ]; then
  find "$PROJECT/native/macos" -maxdepth 1 -type f -name '*.swift' | sort > "$PROJECT_SWIFT_LIST"
fi
if [ -d "$PROJECT/native" ]; then
  find "$PROJECT/native" -maxdepth 1 -type f -name '*.c' | sort | while IFS= read -r project_c; do
    base=$(basename "$project_c" .c)
    obj="$BUILD/project_$base.o"
    clang -O2 -c "$project_c" \
      -I"$PROJECT/native" \
      -I"$ROOT/src/ffi/include" -I"$MOON_HOME/include" \
      -o "$obj"
    printf '%s\n' "$obj" >> "$PROJECT_OBJECT_LIST"
  done
fi

clang -O2 -c "$ROOT/platforms/common/ime_mbt_host.c" \
  -I"$ROOT/src/ffi/include" -I"$MOON_HOME/include" \
  -o "$BUILD/ime_mbt_host.o"

# zstd is loaded dynamically by the host helper (dlopen is in libSystem on
# macOS), so no extra -lzstd / -ldl is required here.
set -- \
  "$SRC_DIR/Sources/ImeMbtBridge.swift" \
  "$SRC_DIR/Sources/ImeMbtController.swift" \
  "$SRC_DIR/Sources/main.swift"
while IFS= read -r project_swift; do
  [ -n "$project_swift" ] || continue
  set -- "$@" "$project_swift"
done < "$PROJECT_SWIFT_LIST"
while IFS= read -r project_obj; do
  [ -n "$project_obj" ] || continue
  set -- "$@" "$project_obj"
done < "$PROJECT_OBJECT_LIST"

swiftc -O \
  -module-cache-path "$BUILD/ModuleCache" \
  -framework Cocoa -framework InputMethodKit \
  -import-objc-header "$SRC_DIR/Sources/Bridging.h" \
  -Xcc -I"$ROOT/src/ffi/include" \
  "$@" \
  "$BUILD/ime_mbt_host.o" \
  "$FFI_ARCHIVE" \
  -o "$APP/Contents/MacOS/$NAME"

echo "Built $APP"
