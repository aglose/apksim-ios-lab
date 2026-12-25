#!/bin/bash
# The software processor of graphics on this machine, without the runner and without Objective-C: `tests/metal/run.sh`, a few seconds.
set -euo pipefail
cd "$(dirname "$0")/../.."
CLANG=${CLANG:-clang-18} OUT=${OUT:-build/native-metal}
mkdir -p "$OUT"
flags=(-std=gnu11 -fwrapv -D_GNU_SOURCE -g -O2 -Wall -Wextra -Wno-missing-field-initializers -Wno-psabi -iquote frameworks/System/Metal)
[ -z "${SANITIZE:-}" ] || flags+=(-fsanitize=address,undefined -fno-sanitize=alignment,float-cast-overflow,shift -fno-sanitize-recover=undefined)
for level in O0 O1 O2 Oz; do  # as LLVM's bitcode for a processor of Apple's, whose layout of memory shaders have too
  "$CLANG" -target arm64-apple-ios15.0 -std=gnu11 -"$level" -ffreestanding -fno-stack-protector -Wno-deprecated-non-prototype -emit-llvm -c -o "$OUT/cases-$level.bc" tests/metal/llvm_cases.c
done
"$CLANG" -c -emit-llvm -O0 -Wno-override-module -o "$OUT/wrong.bc" tests/metal/wrong.ll
"$CLANG" "${flags[@]}" -o "$OUT/test" tests/metal/*.c frameworks/System/Metal/gpu_*.c -lm -lpthread
# With SANITIZE=1 also a number of rounds of tests/metal/fuzz.c, which says what else can be set: FUZZ=0 for none.
export FUZZ=${FUZZ-$([ -z "${SANITIZE:-}" ] && echo 0 || echo 600)}
[ -z "${FUZZ_SECONDS:-}" ] || unset FUZZ
# SPEED=1: how long full screens take.
# XCODE_FIXTURES: a folder of the packages that Xcode made of swift/fixtures; their compiled shaders are tested as well.
made=
if [ -n "${XCODE_FIXTURES:-}" ]; then
  made=$OUT/compiled
  rm -rf "$made"
  mkdir -p "$made"
  for p in "$XCODE_FIXTURES"/*.ipa; do
    name=$(basename "$p" .ipa)
    for lib in default ios12 ios13 ios14; do  # the last three: ShaderOld11, for these systems
      to=$made/$name$( [ $lib = default ] || echo -$lib).metallib
      unzip -p "$p" "Payload/${name%%-*}.app/$lib.metallib" >"$to" 2>/dev/null || rm -f "$to"
    done
  done
fi
"$OUT/test" "$OUT" $made
