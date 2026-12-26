#!/bin/bash
# published-app.sh BUILD_DIR OUT_DIR APP.ipa [runner options]: an app that somebody else published, in a container: no network, no privileges,
# nobody's user, nothing of the machine but the build and the package (read-only) and OUT_DIR. OUT_DIR gets run.log, drive.log and what
# `shot /out/x.png` writes. CMDS="settle; nodes" (separated by ;) go to the control port from inside; KEEP=seconds it may run (60).
# TMP_MB: space for the unpacked app and its state (600, use 1600 for RetroArch).
# IMAGE: the image of the Dockerfile's stage `dev`.
set -eu
[[ ${KEEP:-60} =~ ^[1-9][0-9]*$ ]] || { echo "KEEP must be a positive integer" >&2; exit 2; }
b=$(realpath "$1"); ipa=$(realpath "$3")
# A previous app could have left links or misleading output in an existing directory.
mkdir -p "$(dirname "$2")"
mkdir -m 777 "$2"
o=$(realpath "$2"); shift 3
scripts=$(realpath "$(dirname "$0")/../../../scripts")
[[ ${TMP_MB:-600} =~ ^[1-9][0-9]*$ ]] || { echo "TMP_MB must be a positive integer" >&2; exit 2; }
# Killing the Docker client alone can leave a hung app running. Keep the
# container ID outside all mounts so cleanup can address only this launch.
exec python3 -c 'import pathlib, subprocess, sys, tempfile
with tempfile.TemporaryDirectory() as tmp:
    cid = pathlib.Path(tmp) / "id"
    try:
        status = subprocess.run(["docker", "run", "--cidfile", cid, *sys.argv[2:]],
                                timeout=int(sys.argv[1]) + 30).returncode
    except (subprocess.TimeoutExpired, KeyboardInterrupt) as exc:
        if cid.exists() and (value := cid.read_text().strip()):
            subprocess.run(["docker", "rm", "-f", value], timeout=15)
        status = 124 if isinstance(exc, subprocess.TimeoutExpired) else 130
    sys.exit(status)' "${KEEP:-60}" --rm --init --platform linux/arm64 --network none --cap-drop ALL --security-opt no-new-privileges \
  --user 65534:65534 --read-only --tmpfs /tmp:exec,mode=1777,size="${TMP_MB:-600}m" --memory 3g --pids-limit 400 -e HOME=/tmp -e CMDS="${CMDS:-}" -e KEEP="${KEEP:-60}" \
  -v "$b:/build:ro" -v "$ipa:/app.ipa:ro" -v "$scripts/drive.py:/scripts/drive.py:ro" -v "$o:/out" -w /tmp "${IMAGE:-apksim-ios-dev}" \
  sh -c '/build/apksim-ios-linux --state /tmp/s --data /tmp/d --control 7400 --timeout "$KEEP" "$@" /app.ipa > /out/run.log 2>&1 & p=$!
    driver=0
    if [ -n "$CMDS" ]; then sleep 4; echo "$CMDS" | tr ";" "\n" | sed "s/^ *//" > /tmp/c; set --; while IFS= read -r l; do set -- "$@" "$l"; done < /tmp/c
      python3 /scripts/drive.py 7400 "$@" > /out/drive.log 2>&1 || driver=$?
    fi
    wait $p; status=$?
    echo "exit $status" >> /out/run.log
    if [ "$status" != 0 ]; then exit "$status"; fi
    exit "$driver"' sh "$@"
