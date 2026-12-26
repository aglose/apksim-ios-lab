#!/usr/bin/env python3
"""Offline launch checks for a folder of published IPAs. Each gets a fresh container and output directory.

  python3 handoff/published-suite.py BUILD_DIR IPA_DIR NEW_RESULTS_DIR [--plugin ID ...]

Uses published-app.sh for isolation. IMAGE, KEEP and TMP_MB apply to each launch. The result records the package
hash and whether it reached a screenshot and quit cleanly. Inspect the pictures before drawing UI conclusions.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import sys


def captured(path):
    # The app controls its output folder. Never follow a link or read a pipe on the host.
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError:
        return False
    try:
        info = os.fstat(fd)
        return stat.S_ISREG(info.st_mode) and info.st_size > 32 and os.read(fd, 8) == b"\x89PNG\r\n\x1a\n"
    finally:
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("packages", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--plugin", action="append", default=[])
    args = parser.parse_args()
    apps = sorted(p for p in args.packages.iterdir() if p.suffix.lower() == ".ipa" and not p.is_symlink() and p.is_file())
    if not apps or not (args.build / "apksim-ios-linux").is_file():
        parser.error("expected a built runner and at least one IPA")
    args.output.mkdir(parents=True)
    command = Path(__file__).with_name("published-app.sh").resolve()
    options = [s for plugin in args.plugin for s in ("--plugin", plugin)]
    env = dict(os.environ, CMDS="settle;shot /out/start.png;nodes;gaps;quit")
    failed = 0
    with (args.output / "results.jsonl").open("x") as report:
        for i, ipa in enumerate(apps, 1):
            digest = hashlib.sha256()
            with ipa.open("rb") as f:
                for chunk in iter(lambda: f.read(1048576), b""):
                    digest.update(chunk)
            out = args.output / f"{i:03d}"
            code = subprocess.run([command, args.build, out, ipa, *options], env=env).returncode
            ok = code == 0 and captured(out / "start.png")
            row = dict(package=ipa.name, sha256=digest.hexdigest(), directory=out.name, status=code, passed=ok)
            print(json.dumps(row), file=report, flush=True)
            print("PASS" if ok else "FAIL", out.name, repr(ipa.name), code, flush=True)
            failed += not ok
    print(f"{len(apps) - failed} passed, {failed} failed")
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
