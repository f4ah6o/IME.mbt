#!/bin/sh
# Build the MoonBit foreign library and run the C ABI test standalone.
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
cd "$ROOT"
moon build --target native --release
BUILD="$ROOT/build/c_abi_test"
cmake -S "$ROOT/tests/c_abi" -B "$BUILD"
cmake --build "$BUILD"
ctest --test-dir "$BUILD" --output-on-failure
