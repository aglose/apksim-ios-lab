#!/usr/bin/env python3
"""How the coresim runner installs an app and asks it questions, without a simulator or a Mac.

  - sim_install_test.c: the retries and the wait for a booted simulator, with a scripted simctl and clock;
  - the functions of sim_pool.m between that logic and simctl, cut out of the file and built with the real ios_archive.m,
    against a stand-in simctl that hangs, dies, refuses or works: which of those is an answer, and what --fresh removes;
  - sim_app_test.c: what it makes of an app that is busy, hangs, ends or has no window yet, with a stand-in shim;
  - every limit of the runner is in sim_limits.h and in the sum that the macOS E2E scripts wait for (ios_limits.py).
Needs clang.
"""
import importlib.util
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CORESIM = ROOT / "native/ios/coresim"
COMMON = ROOT / "native/ios/common"
sys.path.insert(0, str(ROOT / "scripts"))
import ios_limits  # noqa: E402

CUT = ("pool_err", "simctl_why", "sim_pool_simctl", "install_simctl", "install_pause_ms", "install_now_ms", "install_log",
       "install_host", "last_line", "sim_pool_install_app", "sim_pool_terminate_app", "sim_pool_app_container")

HARNESS = r"""
#include "ios_archive.h"
#include "sim_install.h"
#include "sim_pool.h"
#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#ifndef __APPLE__
extern char **environ;
char ***_NSGetEnviron(void) { return &environ; }
#endif
struct ApksimSimPool { char pool_dir[PATH_MAX]; char udid[128]; _Atomic int app_pid; bool created; };
static int64_t apksim_mono_nanos(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
@CUT@
int main(int argc, char **argv) {  // FRESH CREATED
  (void)argc;
  struct ApksimSimPool pool = {.pool_dir = "/pool", .udid = "UDID", .created = atoi(argv[2])};
  char err[1536] = "";
  bool ok = sim_pool_install_app(&pool, "/a.app", "an.app", atoi(argv[1]), err, sizeof(err));
  printf("%s %s\n", ok ? "ok" : "no", err);
  return 0;
}
"""

# Stands in for `/usr/bin/xcrun simctl --set POOL VERB ...`. Line N of the file for VERB says what its call N does, and the
# last line holds for all later ones.
SIMCTL = r"""#!/bin/sh
cd "@DIR@" || exit 99
verb=$4
echo "$verb" >> calls
n=$(grep -c "^$verb\$" calls)
[ -f "$verb" ] || exit 0
step=$(sed -n "${n}p" "$verb")
[ -n "$step" ] || step=$(tail -n 1 "$verb")
eval "$step"
"""
HANG = "echo Installing; exec sleep 30"


def cut(text: str, name: str) -> str:
    """The definition of a function whose body ends at the first line that is only a brace."""
    m = re.search(r"^(?:static )?[\w *]+?\b" + name + r"\([^;{]*\)(?: __attribute__[^;{]*)? \{.*?^\}\n", text, re.S | re.M)
    if not m:
        raise SystemExit(f"ios-install-check: sim_pool.m has no function {name}")
    return m.group(0)


class Checks:
    def __init__(self):
        self.failed = 0

    def check(self, ok, what, detail=""):
        print(f"{'ok  ' if ok else 'FAIL'} {what}" + (f": {detail}" if detail and not ok else ""))
        self.failed += not ok


def check_limits(c: Checks):
    c.check(not ios_limits.not_counted(), "every limit is in the E2E scripts' sum or named as not part of it", str(ios_limits.not_counted()))
    known = ios_limits.limits()
    c.check(ios_limits.ELSEWHERE <= set(known), "and none of those names is out of date", str(ios_limits.ELSEWHERE - set(known)))
    for name in ("sim_pool.m", "sim_diet.m"):
        text = (CORESIM / name).read_text(encoding="utf-8")
        bare = re.findall(r"(?:simctl(?:_why)?|apksim_spawn_(?:run|exec))\([^;{]*?\b\d{4,}\b[^;{]*?\)", text)
        c.check(not bare, f"{name} takes its limits from sim_limits.h", str(bare))
        used = set(re.findall(r"\bSIM_\w+_MS\b", text))
        c.check(used and used <= set(known), f"and the header has those of {name}", str(used - set(known)))
    install = ios_limits.install_ms(known) / 1000.0
    c.check(ios_limits.cold_start_seconds() > ios_limits.warm_start_seconds() > install + ios_limits.MARGIN_SECONDS,
            "the E2E scripts wait longer than all attempts of an install take")


def build(tmp: Path) -> Path:
    spec = importlib.util.spec_from_file_location("ios_archive_check", ROOT / "scripts/ios-archive-check.py")
    archive_check = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(archive_check)
    text = (CORESIM / "sim_pool.m").read_text(encoding="utf-8")
    code = "\n".join(cut(text, name) for name in CUT)
    assert code.count('"/usr/bin/xcrun"') == 1
    code = code.replace('"/usr/bin/xcrun"', f'"{tmp}/simctl"')
    (tmp / "harness.c").write_text(HARNESS.replace("@CUT@", code), encoding="utf-8")
    # The same limits, short. In front of the real header, whose include guard then leaves that one out.
    short = (CORESIM / "sim_limits.h").read_text(encoding="utf-8")
    short = re.sub(r"^(#define SIM_\w+_MS) (\d+)", lambda m: f"{m[1]} {2000 if 'LIMIT' in m[1] else 1000}", short, flags=re.M)
    (tmp / "short_limits.h").write_text(short, encoding="utf-8")
    source, flags = archive_check.portable_source(tmp)
    binary = tmp / "harness"
    subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-pthread",
                    "-include", str(tmp / "short_limits.h"), "-I", str(COMMON), "-I", str(CORESIM), *flags,
                    str(tmp / "harness.c"), str(source), str(CORESIM / "sim_install.c"), "-o", str(binary)], check=True)
    (tmp / "simctl").write_text(SIMCTL.replace("@DIR@", str(tmp)))
    (tmp / "simctl").chmod(0o755)
    return binary


def check_installs(c: Checks, tmp: Path):
    binary = build(tmp)

    def install(steps: dict, fresh=0, created=0):
        for name in ("calls", "install", "uninstall", "get_app_container", "terminate"):
            (tmp / name).unlink(missing_ok=True)
        for verb, lines in steps.items():
            (tmp / verb).write_text("\n".join(lines) + "\n")
        r = subprocess.run([str(binary), str(fresh), str(created)], capture_output=True, text=True, timeout=60)
        return r.stdout.strip(), (tmp / "calls").read_text().split(), r.stderr

    out, calls, log = install({"install": [HANG, "exit 0"]})
    c.check(out == "ok" and calls == ["install"] * 2, "an install that hangs is made again", f"{out} {calls} {log}")
    c.check("attempt 1 of 3 got no verdict" in log and "no answer in 2 s: Installing" in log, "and the log says that it hung", log)
    out, calls, log = install({"install": [HANG]})
    c.check(calls == ["install"] * 3 and out == "no simctl install failed: no verdict in 3 attempts; last: no answer in 2 s: Installing",
            "one that always hangs fails after three, and says so", f"{out} {calls}")
    out, calls, log = install({"install": ["kill -9 $$", "exit 0"]})
    c.check(out == "ok" and calls == ["install"] * 2 and "killed by signal 9" in log, "one that dies of a signal is made again", f"{out} {calls} {log}")
    out, calls, log = install({"install": ["echo 'Missing bundle ID.' >&2; exit 22", "exit 0"]})
    c.check(out == "no simctl install failed: exit status 22: Missing bundle ID." and calls == ["install"] and not log,
            "one that simctl refuses is not", f"{out} {calls} {log}")
    out, calls, _ = install({"install": [HANG, "echo bad; exit 16", "exit 0"]})
    c.check(out == "no simctl install failed: exit status 16: bad" and calls == ["install"] * 2, "nor when an attempt before it hung", f"{out} {calls}")

    out, calls, _ = install({}, fresh=1)
    c.check(out == "ok" and calls == ["terminate", "uninstall", "install"], "--fresh removes the app of an earlier run", f"{out} {calls}")
    out, calls, _ = install({}, fresh=1, created=1)
    c.check(out == "ok" and calls == ["install"], "but asks nothing of a simulator that this run created", f"{out} {calls}")
    out, calls, _ = install({}, fresh=0)
    c.check(out == "ok" and calls == ["install"], "and without --fresh the app stays", f"{out} {calls}")
    out, calls, _ = install({"uninstall": ["echo busy; exit 5"], "get_app_container": ["echo /data"]}, fresh=1)
    c.check(out == "no --fresh could not remove the installed app: exit status 5: busy" and "install" not in calls,
            "an app that --fresh cannot remove is an error", f"{out} {calls}")


def main() -> int:
    if not shutil.which("clang"):
        print("ios-install-check: clang is not installed", file=sys.stderr)
        return 2
    c = Checks()
    with tempfile.TemporaryDirectory(prefix="apksim-ios-install-") as td:
        tmp = Path(td).resolve()
        subprocess.run(["clang", "-O1", "-g", "-Wall", "-Wextra", "-Werror", "-fsanitize=address,undefined",
                        "-fno-sanitize-recover=all", str(CORESIM / "sim_install.c"), str(CORESIM / "sim_install_test.c"),
                        "-o", str(tmp / "logic")], check=True)
        c.check(subprocess.run([str(tmp / "logic")]).returncode == 0, "sim_install_test.c")
        subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-Wall", "-Wextra", "-Werror", "-pthread", "-DSIM_APP_REPLY_MS=800",
                        "-fsanitize=address,undefined", "-fno-sanitize-recover=all", str(CORESIM / "sim_app.c"),
                        str(CORESIM / "sim_app_test.c"), "-o", str(tmp / "app")], check=True)
        c.check(subprocess.run([str(tmp / "app")]).returncode == 0, "sim_app_test.c")
        check_limits(c)
        check_installs(c, tmp)
    print(f"ios-install-check: {'PASS' if not c.failed else f'{c.failed} FAILED'}")
    return 1 if c.failed else 0


if __name__ == "__main__":
    sys.exit(main())
