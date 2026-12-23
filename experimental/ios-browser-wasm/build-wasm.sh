#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC="$ROOT/wasm/ios_uikit_runtime.c"
OUT="$ROOT/public/ios_uikit_runtime.wasm"
mkdir -p "$ROOT/public"

CLANG="${CLANG:-}"
WASM_LD="${WASM_LD:-}"

if [ -z "$CLANG" ]; then
  for c in /opt/homebrew/opt/llvm/bin/clang /usr/local/opt/llvm/bin/clang clang; do
    if command -v "$c" >/dev/null 2>&1; then
      CLANG="$c"
      break
    fi
  done
fi

if [ -z "$WASM_LD" ]; then
  for l in /opt/homebrew/bin/wasm-ld /opt/homebrew/opt/lld/bin/wasm-ld /usr/local/bin/wasm-ld wasm-ld; do
    if command -v "$l" >/dev/null 2>&1; then
      WASM_LD="$l"
      break
    fi
  done
fi

if [ -z "$CLANG" ] || [ -z "$WASM_LD" ]; then
  echo "ERROR: Need wasm32-capable clang and wasm-ld (e.g. brew install llvm lld)." >&2
  exit 1
fi

"$CLANG" \
  --target=wasm32 \
  -O2 \
  -fno-builtin \
  -nostdlib \
  -fuse-ld="$WASM_LD" \
  -Wl,--no-entry \
  -Wl,--export-all \
  -Wl,--initial-memory=4194304 \
  "$SRC" \
  -o "$OUT"

echo "Built $OUT ($(wc -c < "$OUT" | tr -d ' ') bytes)"
