#!/bin/bash
# published-app.sh BUILD_DIR OUT_DIR APP.ipa [runner options]: an app that somebody else published, in a container: no network, no privileges,
# nobody's user, nothing of the machine but the build and the package (read-only) and OUT_DIR. OUT_DIR gets run.log, drive.log and what
# `shot /out/x.png` writes. CMDS="settle; nodes" (separated by ;) go to the control port from inside; KEEP=seconds it may run (60).
# IMAGE: the image of the Dockerfile's stage `dev`.
set -eu
b=$(realpath "$1"); mkdir -p "$2"; chmod 777 "$2"; o=$(realpath "$2"); ipa=$(realpath "$3"); shift 3
scripts=$(realpath "$(dirname "$0")/../../../scripts")
exec timeout $((${KEEP:-60} + 30)) docker run --rm --init --platform linux/arm64 --network none --cap-drop ALL --security-opt no-new-privileges \
  --user 65534:65534 --read-only --tmpfs /tmp:exec,mode=1777,size=600m --memory 3g --pids-limit 400 -e HOME=/tmp -e CMDS="${CMDS:-}" -e KEEP="${KEEP:-60}" \
  -v "$b:/build:ro" -v "$ipa:/app.ipa:ro" -v "$scripts:/scripts:ro" -v "$o:/out" -w /tmp "${IMAGE:-apksim-ios-dev}" \
  sh -c '/build/apksim-ios-linux --state /tmp/s --data /tmp/d --control 7400 --timeout "$KEEP" "$@" /app.ipa > /out/run.log 2>&1 & p=$!
    if [ -n "$CMDS" ]; then sleep 4; echo "$CMDS" | tr ";" "\n" | sed "s/^ *//" > /tmp/c; set --; while IFS= read -r l; do set -- "$@" "$l"; done < /tmp/c
      python3 /scripts/drive.py 7400 "$@" > /out/drive.log 2>&1; fi; wait $p; echo "exit $?" >> /out/run.log' sh "$@"
