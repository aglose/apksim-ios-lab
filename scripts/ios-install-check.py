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

CUT = ("pool_err", "sim_pool_limit_calls", "sim_pool_time_left", "sim_pool_last_why", "simctl_why", "sim_pool_simctl", "install_simctl", "install_pause_ms", "install_now_ms", "install_log",
       "install_host", "last_line", "sim_pool_install_app", "sim_pool_terminate_app", "sim_pool_app_container",
       "sim_pool_shim_port", "sim_pool_launch_app")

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
#else
#include <crt_externs.h>
#endif
struct ApksimSimPool {
  char pool_dir[PATH_MAX], udid[128], net_proxy[256], ca_cert_path[PATH_MAX], timezone[64], shim_port_file[PATH_MAX],
      container[PATH_MAX];
  _Atomic int app_pid;
  bool created, offline;
};
static _Thread_local int64_t t_deadline_ms;
static _Thread_local char t_last_why[512];
static int own_path(char *buf, uint32_t *size) {  // no library for the app beside this program
  snprintf(buf, *size, "/nowhere/harness");
  return 0;
}
#define _NSGetExecutablePath own_path
static int64_t apksim_mono_nanos(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
@CUT@
int main(int argc, char **argv) {  // FRESH CREATED | launch URL BUDGET_MS | calls
  struct ApksimSimPool pool = {.pool_dir = "/pool", .udid = "UDID", .created = atoi(argv[2])};
  char err[1536] = "";
  if (!strcmp(argv[1], "launch")) {
    sim_pool_limit_calls(atoi(argv[3]));
    bool launched = sim_pool_launch_app(&pool, "an.app", argv[2], err, sizeof(err));
    printf("%s %d %s\n", launched ? "ok" : "no", (int)pool.app_pid, err);
    return argc < 4;
  }
  if (!strcmp(argv[1], "container")) {  // twice, then once more after an install
    for (int i = 0; i < 3; i++) {
      char path[PATH_MAX];
      if (i == 2) sim_pool_install_app(&pool, "/a.app", "an.app", false, err, sizeof(err));
      printf("%s;", sim_pool_app_container(&pool, "an.app", path, sizeof(path)) ? path : "no");
    }
    return 0;
  }
  if (!strcmp(argv[1], "calls")) {  // two calls of a command that has 1500 ms, then one without that limit
    const char *args[] = {"spawn", "UDID", NULL};
    sim_pool_limit_calls(1500);
    for (int i = 0; i < 3; i++) {
      if (i == 2) sim_pool_limit_calls(0);
      int rc = sim_pool_simctl(&pool, args, 1000, NULL);
      printf("%d %s;", rc, sim_pool_last_why());
    }
    return 0;
  }
  bool ok = sim_pool_install_app(&pool, "/a.app", "an.app", atoi(argv[1]), err, sizeof(err));
  printf("%s %s\n", ok ? "ok" : "no", err);
  return 0;
}
"""

# What sim_controls.m does around a command, with commands that only take time.
QUEUE = r"""
#include "ios_protocol.h"
#include "sim_limits.h"
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
typedef struct { const char *bundle_id; } Info;
typedef struct { pthread_mutex_t cmd_lock; void *pool, *capture; Info app_info; char network_mode[16]; } ApksimSimControls;
static _Thread_local int64_t t_deadline_ms;
int64_t apksim_mono_nanos(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
static bool sim_pool_launch_app(void *pool, const char *id, const char *url, char *err, size_t cap);
static bool sim_controls_wait_window(void *pool, int ms) { return pool || ms; }
static bool sim_pool_offline(void *pool) { return pool; }
static void sim_capture_request_redraw(void *capture) { (void)capture; }
@CUT@
static int launch_ms;
static bool sim_pool_launch_app(void *pool, const char *id, const char *url, char *err, size_t cap) {
  (void)pool, (void)id, (void)url, (void)err, (void)cap;
  launch_ms = sim_pool_time_left(99999);
  return true;
}
static int handle_command_locked(ApksimSimControls *c, const char *line, int argc, char **argv, char *reply, size_t cap, char **heap) {
  (void)argc, (void)heap;
  if (!strcmp(argv[0], "quit")) { snprintf(reply, cap, "ok"); return 1; }
  usleep((useconds_t)atoi(line) * 1000);
  int left = sim_pool_time_left(99999);
  if (!strcmp(argv[0], "relaunch")) { char err[8]; (void)launch_app(c, NULL, err, sizeof(err)); left = launch_ms; }
  snprintf(reply, cap, "left %d", left);
  return 0;
}
@HANDLE@
static ApksimSimControls ctrl;
static void send(const char *ms, const char *verb) {
  char reply[128] = "", *heap = NULL, *argv[] = {(char *)verb};
  int64_t began = apksim_mono_nanos();
  int rc = sim_controls_handle_command(&ctrl, ms, 1, argv, reply, sizeof(reply), &heap);
  printf("%d %lld %s\n", rc, (long long)((apksim_mono_nanos() - began) / 1000000), reply);
}
static void *first(void *ms) { send(ms, "slow"); return NULL; }
int main(int argc, char **argv) {  // MS_OF_THE_FIRST SECOND_VERB
  pthread_mutex_init(&ctrl.cmd_lock, NULL);
  pthread_t th;
  if (argc < 3) { send(argv[1], "relaunch"); return 0; }
  pthread_create(&th, NULL, first, argv[1]);
  usleep(100000);
  send("0", argv[2]);
  pthread_join(th, NULL);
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
    """The definition of a function whose body ends on its first line, or at the first line that is only a brace."""
    m = re.search(r"^(?:static )?[\w *]+?\b" + name + r"\([^;{]*\)(?: __attribute__[^;{]*)? \{(?:[^\n]*\}|.*?^\})\n", text, re.S | re.M)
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
    controls = (CORESIM / "sim_controls.m").read_text(encoding="utf-8")
    silent = [s for s in re.findall(r'"(error: simctl [^"]*)"', controls) if "%s" not in s.split("failed")[-1]]
    c.check(not silent, "every reply about a failed simctl call says how it ended", str(silent))
    replies = [int(s) for s in re.findall(r"settimeout\([^\n]*?(\d+)\)", (ROOT / "scripts/ctl.py").read_text(encoding="utf-8"))]
    c.check(replies and known["SIM_CONTROL_MS"] / 1000 < min(replies), "a control command gives up before ctl.py does", str(replies))
    for name in ("ctl.py", "drive.py"):
        waits = re.search(r"else (\d+) if cmd.startswith\(STARTS_APP\)", (ROOT / "scripts" / name).read_text(encoding="utf-8"))
        c.check(waits and int(waits[1]) * 1000 > known["SIM_CONTROL_MS"] + known["SIM_RELAUNCH_MS"] + known["SIM_APP_REPLY_MS"],
                f"{name} waits for a command that starts the app again", str(waits))
    for name in ("sim_pool.m", "sim_diet.m", "sim_controls.m", "sim_capture.m", "sim_input.m"):
        text = (CORESIM / name).read_text(encoding="utf-8")
        bare = re.findall(r"(?:simctl(?:_why|_ok)?|apksim_spawn_(?:run|exec))\([^;{]*?\b\d{4,}\b[^;{]*?\)", text)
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
    assert code.count('"/usr/bin/xcrun"') == 2
    code = code.replace('"/usr/bin/xcrun"', f'"{tmp}/simctl"')
    (tmp / "harness.c").write_text(HARNESS.replace("@CUT@", code), encoding="utf-8")
    # The same limits, short. In front of the real header, whose include guard then leaves that one out.
    short = (CORESIM / "sim_limits.h").read_text(encoding="utf-8")
    short = re.sub(r"^(#define SIM_\w+_MS) (\d+)", lambda m: f"{m[1]} {2000 if 'LIMIT' in m[1] or 'CONTROL' in m[1] else 1000}", short, flags=re.M)
    (tmp / "short_limits.h").write_text(short, encoding="utf-8")
    source, flags = archive_check.portable_source(tmp)
    binary = tmp / "harness"
    subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-pthread",
                    "-include", str(tmp / "short_limits.h"), "-I", str(COMMON), "-I", str(CORESIM), *flags,
                    str(tmp / "harness.c"), str(source), str(CORESIM / "sim_install.c"), "-o", str(binary)], check=True)
    (tmp / "simctl").write_text(SIMCTL.replace("@DIR@", str(tmp)))
    (tmp / "simctl").chmod(0o755)
    return binary


def check_queue(c: Checks, tmp: Path):
    """After build(), which writes the short limits: 2 s for a command, 1 s of it in the queue, 1 s for a relaunch."""
    pool, controls = ((CORESIM / name).read_text(encoding="utf-8") for name in ("sim_pool.m", "sim_controls.m"))
    code = "\n".join([cut(pool, "sim_pool_limit_calls"), cut(pool, "sim_pool_time_left"), cut(controls, "launch_app")])
    (tmp / "queue.c").write_text(QUEUE.replace("@CUT@", code).replace("@HANDLE@", cut(controls, "sim_controls_handle_command")))
    subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-pthread", "-include", str(tmp / "short_limits.h"), "-I", str(COMMON),
                    "-I", str(CORESIM), str(tmp / "queue.c"), "-o", str(tmp / "queue")], check=True)

    def send(*args):
        out = subprocess.run([str(tmp / "queue"), *args], capture_output=True, text=True, timeout=30).stdout
        rc, ms, reply = out.splitlines()[0 if len(args) == 1 or int(args[0]) > 1500 else 1].split(" ", 2)
        return rc, int(ms), reply

    rc, ms, reply = send("600", "next")
    c.check(rc == "0" and 400 <= ms < 900 and reply.startswith("left 1") and int(reply.split()[1]) < 1600,
            "a command's wait for an earlier one is part of its time", f"{rc} {ms} {reply}")
    rc, ms, reply = send("2500", "next")
    c.check(ms < 1500 and reply == "error: busy: an earlier control command is still running", "and it does not wait for ever", f"{rc} {ms} {reply}")
    rc, ms, reply = send("2500", "quit")
    c.check(rc == "1" and ms < 1500 and reply == "ok", "quit does without its turn then", f"{rc} {ms} {reply}")
    rc, ms, reply = send("2300")
    c.check(900 < int(reply.split()[1]) <= 1000, "a command that stopped the app has time of its own to start it again", reply)


def check_installs_and_launches(c: Checks, tmp: Path):
    binary = build(tmp)

    def install(steps: dict, fresh=0, created=0):
        return harness(steps, fresh, created)

    def harness(steps: dict, *args):
        for name in ("calls", "install", "uninstall", "get_app_container", "terminate", "launch", "openurl", "spawn"):
            (tmp / name).unlink(missing_ok=True)
        for verb, lines in steps.items():
            (tmp / verb).write_text("\n".join(lines) + "\n")
        r = subprocess.run([str(binary), *map(str, args)], capture_output=True, text=True, timeout=60)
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

    works = "echo an.app: 4711"
    out, calls, log = harness({"launch": [HANG, works]}, "launch", "", 0)
    c.check(out == "ok 4711" and calls == ["launch"] * 2 and "launch attempt 1 of 2 got no verdict: no answer in 2 s" in log,
            "a launch that hangs is made again, and the log says so", f"{out} {calls} {log}")
    out, calls, _ = harness({"launch": [HANG]}, "launch", "", 0)
    c.check(out == "no 0 simctl launch an.app failed: no answer in 2 s: Installing" and calls == ["launch"] * 2,
            "one that always hangs fails after two", f"{out} {calls}")
    out, calls, _ = harness({"launch": ["echo no such app; exit 4", works]}, "launch", "", 0)
    c.check(out == "no 0 simctl launch an.app failed: exit status 4: no such app" and calls == ["launch"],
            "one that simctl refuses is not made again", f"{out} {calls}")
    out, calls, _ = harness({"launch": [HANG, works]}, "launch", "", 1500)
    c.check(out == "no 0 simctl launch an.app failed: no answer in 1.5 s: Installing" and calls == ["launch"],
            "nor one whose command has no time left", f"{out} {calls}")
    out, calls, _ = harness({"launch": [works], "openurl": ["echo no handler; exit 5"]}, "launch", "x://y", 0)
    c.check(out == "no 4711 the app was launched, but simctl openurl failed: exit status 5: no handler",
            "a URL that does not open is an error", f"{out} {calls}")
    out, calls, _ = harness({"get_app_container": [f"echo {tmp}", "echo /", HANG]}, "container", 0)
    c.check(out == f"{tmp};{tmp};/;" and calls == ["get_app_container", "install", "get_app_container"],
            "the app's folder is asked for once per install", f"{out} {calls}")
    out, calls, _ = harness({"get_app_container": ["echo busy; exit 5", "echo /"]}, "container", 0)
    c.check(out == "no;/;/;" and len(calls) == 4, "and again when there was no answer", f"{out} {calls}")
    out, calls, _ = harness({"spawn": [HANG]}, "calls", 0)
    parts = out.split(";")
    c.check(len(calls) == 3 and parts[0] == parts[2] == "-1 no answer in 1 s: Installing"
            and re.match(r"-1 no answer in 0\.[45]\d* s", parts[1]),
            "the calls of a control command share its time, and later ones have their own again", out)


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
        check_installs_and_launches(c, tmp)
        check_queue(c, tmp)
    print(f"ios-install-check: {'PASS' if not c.failed else f'{c.failed} FAILED'}")
    return 1 if c.failed else 0


if __name__ == "__main__":
    sys.exit(main())
