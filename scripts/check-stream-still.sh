#!/bin/bash
# Checks what a stream's writer sends when a settled screen's still frame comes before it took the last video frame
# (dev.apksim.FrameStream.Subscriber): the still after that frame, and none after a newer frame, an overflow or a close.
# Exits 1 if any check fails. Needs work/apksim.jar (scripts/build.sh).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/jdk.sh"
exec "$JDK/bin/java" -cp "$ROOT/work/apksim.jar" dev.apksim.FrameStreamCheck
