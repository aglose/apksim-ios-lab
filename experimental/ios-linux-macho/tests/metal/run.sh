#!/bin/bash
# The software processor of graphics on this machine, without the runner and without Objective-C: `tests/metal/run.sh`, a few seconds.
set -euo pipefail
cd "$(dirname "$0")/../.."
CLANG=${CLANG:-clang-18} OUT=${OUT:-build/native-metal}
mkdir -p "$OUT"
flags=(-std=gnu11 -D_GNU_SOURCE -g -O2 -Wall -Wextra -Wno-missing-field-initializers -iquote frameworks/System/Metal)
[ -z "${SANITIZE:-}" ] || flags+=(-fsanitize=address,undefined -fno-sanitize=alignment,float-cast-overflow,shift)
"$CLANG" "${flags[@]}" -o "$OUT/test" tests/metal/*.c frameworks/System/Metal/gpu_*.c -lm -lpthread
"$OUT/test" "$@"
