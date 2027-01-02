#!/usr/bin/env python3
"""How the coresim runner installs an app and asks it questions, without a simulator or a Mac.

  - sim_install_test.c: the retries and the wait for a booted simulator, with a scripted simctl and clock;
  - the functions of sim_pool.m between that logic and simctl, cut out of the file and built with the real ios_archive.m,
    against a stand-in simctl that hangs, dies, refuses or works: which of those is an answer, and what --fresh removes;
  - sim_app_test.c: what it makes of an app that is busy, hangs, ends or has no window yet, with a stand-in shim;
  - sim_controls.m: the network commands with delayed, missing or refused replies, and time spent in the command queue;
  - sim_diet.c with the boot of sim_pool.m, against a stand-in simulator that keeps overrides over a boot, or does not, and whose
    launchctl stops all, some or none of what it is told to: what is asked, what is reported, and what comes back;
  - every limit of the runner is in sim_limits.h and in the sum that the macOS E2E scripts wait for (ios_limits.py).
Needs clang.
"""
import importlib.util
import io
import os
import plistlib
import re
import runpy
import shutil
import struct
import subprocess
import sys
import tempfile
import threading
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
CORESIM = ROOT / "native/ios/coresim"
COMMON = ROOT / "native/ios/common"
sys.path.insert(0, str(ROOT / "scripts"))
import ios_limits  # noqa: E402

CUT = ("pool_err", "sim_pool_limit_calls", "sim_pool_time_left", "sim_pool_last_why", "simctl_why", "sim_pool_simctl", "install_simctl", "install_pause_ms", "install_now_ms", "install_log",
       "install_host", "last_line", "sim_pool_install_app", "sim_pool_terminate_app", "sim_pool_app_container",
       "sim_pool_shim_port", "end_stuck_spotlight", "watch_app_starts", "sim_pool_launch_app", "sim_pool_configure_network")

HARNESS = r"""
#include "ios_archive.h"
#include "sim_install.h"
#include "sim_pool.h"
#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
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
  char pool_dir[PATH_MAX], lock_dir[PATH_MAX], udid[128], net_proxy[256], ca_cert_path[PATH_MAX], timezone[64], shim_port_file[PATH_MAX],
      container[PATH_MAX];
  _Atomic int app_pid;
  bool created, offline;
};
bool sim_pool_state(const ApksimSimPool *pool, unsigned flag) { return false; }
void sim_pool_set_state(ApksimSimPool *pool, unsigned flag, bool on) {}
static _Thread_local int64_t t_deadline_ms;
static _Thread_local char t_last_why[512];
static int own_path(char *buf, uint32_t *size) {  // no library for the app beside this program
  snprintf(buf, *size, "/nowhere/harness");
  return 0;
}
#define _NSGetExecutablePath own_path
static int64_t clock_ms;  // the actual clock sample the pool used to set or read its deadline
static int64_t apksim_mono_nanos(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  clock_ms = (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
  return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
@CUT@
int main(int argc, char **argv) {  // FRESH CREATED | launch URL BUDGET_MS | calls
  struct ApksimSimPool pool = {.pool_dir = "/pool", .lock_dir = "/pool", .udid = "UDID", .created = atoi(argv[2])};
  char err[1536] = "";
  if (!strcmp(argv[1], "ca")) {
    if (argv[2][0] && !sim_pool_configure_network(&pool, NULL, argv[2], err, sizeof(err))) return 2;
    bool ok = sim_pool_configure_network(&pool, NULL, "new.pem", err, sizeof(err));
    printf("%s %s", ok ? "ok" : "no", err);
    if (!sim_pool_launch_app(&pool, "an.app", NULL, err, sizeof(err))) return 3;
    return 0;
  }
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
    int64_t start_ms = clock_ms;
    for (int i = 0; i < 3; i++) {
      if (i == 2) sim_pool_limit_calls(0);
      int rc = sim_pool_simctl(&pool, args, 1000, NULL);
      printf("%d %s;", rc, sim_pool_last_why());
      if (i == 1) printf("%lld;", (long long)(clock_ms - start_ms));
    }
    return 0;
  }
  bool ok = sim_pool_install_app(&pool, "/a.app", "an.app", atoi(argv[1]), err, sizeof(err));
  printf("%s %s\n", ok ? "ok" : "no", err);
  return 0;
}
"""

# The command queue and network handler from sim_controls.m, with a scripted answer from the app.
CONTROLS = r"""
#include "sim_controls.h"
#include "sim_app.h"
#include "sim_limits.h"
#include <ctype.h>
#include <limits.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
@STRUCT@
struct ApksimSimPool { bool offline; char shim_port_file[2], ca_cert_path[PATH_MAX]; };
static _Thread_local int64_t t_deadline_ms;
int64_t apksim_mono_nanos(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
static const char *answer;
char *sim_app_ask(const ApksimSimPool *pool, const char *line, bool *silent) {
  printf("%s -> ", line);  // only when the command actually reached the transport
  *silent = !strcmp(answer, "timeout");
  if (*silent || !sim_pool_has_shim(pool) || !strcmp(answer, "lost")) return NULL;
  return strdup(answer);
}
bool sim_pool_configure_network(ApksimSimPool *pool, const char *proxy, const char *ca, char *err, size_t cap) {
  (void)proxy;
  if (strcmp(answer, "failed")) {
    if (ca) snprintf(pool->ca_cert_path, sizeof(pool->ca_cert_path), "%s", ca);
    return true;
  }
  snprintf(err, cap, "configuration failed");
  return false;
}
bool sim_controls_wait_window(const ApksimSimPool *pool, int ms) { return pool || ms; }
void sim_capture_request_redraw(ApksimSimCapture *capture) { (void)capture; }
@CUT@
static int launch_ms;
bool sim_pool_launch_app(ApksimSimPool *pool, const char *id, const char *url, char *err, size_t cap) {
  (void)pool, (void)id, (void)url, (void)err, (void)cap;
  launch_ms = sim_pool_time_left(99999);
  return !answer || strcmp(answer, "failed");
}
static int handle_command_locked(ApksimSimControls *c, const char *line, int argc, char **argv, char *reply, size_t cap, char **heap) {
  (void)heap;
  if (!strcmp(argv[0], "network")) return network_command(c, line, argc, argv, reply, cap);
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
  ApksimSimPool pool = {.shim_port_file = "x"};
  ctrl.pool = &pool;
  if (!strcmp(argv[1], "network")) {  // ANSWER COMMAND pairs
    if (!strcmp(argv[2], "absent")) pool.shim_port_file[0] = 0;
    for (int i = 2; i < argc; i += 2) {
      answer = argv[i];
      char *line = argv[i + 1], *words = strdup(line), *args[8], *heap = NULL, reply[512] = "";
      int n = 0;
      for (char *w = strtok(words, " "); w && n < 8; w = strtok(NULL, " ")) args[n++] = w;
      if (!strcmp(args[0], "restart")) {
        if (!launch_app(&ctrl, NULL, reply, sizeof(reply))) puts("launch failed");
      } else {
        sim_controls_handle_command(&ctrl, line, n, args, reply, sizeof(reply), &heap);
        puts(reply);
      }
      free(words);
    }
    return 0;
  }
  pthread_t th;
  if (argc < 3) { send(argv[1], "relaunch"); return 0; }
  pthread_create(&th, NULL, first, argv[1]);
  usleep(100000);
  send("0", argv[2]);
  pthread_join(th, NULL);
  return 0;
}
"""

# sim_diet.c as it is, with the functions of sim_pool.m that start a simulator.
DIET = r"""
#include "ios_archive.h"
#include "ios_protocol.h"
#include "sim_install.h"
#include "sim_diet.h"
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/file.h>
#ifndef __APPLE__
// This stand-alone driver also links ios_archive.c for apksim_spawn_run.
extern char **environ;
char ***_NSGetEnviron(void) { return &environ; }
#endif
struct ApksimSimPool {
  char pool_dir[PATH_MAX], udid[128], runtime_root[PATH_MAX], lock_dir[PATH_MAX], shared_dir[PATH_MAX];
  int lock_fd, shared_fd;
  unsigned state;
};
static _Thread_local int64_t t_deadline_ms;
static _Thread_local char t_last_why[512];
int64_t apksim_mono_nanos(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
@CUT@
int main(int argc, char **argv) {  // run ROOT LOCK BOOTED PROFILE KEEP | keep LIST | key NAME | binary PATH | permission NAME
  char err[1024] = "", names[320];
  unsigned keep = 0;
  if (!strcmp(argv[1], "locks")) {
    ApksimSimPool pooled = {.lock_dir = "local", .shared_dir = "shared"};
    ApksimSimPool external = {.shared_fd = -1, .lock_dir = "shared", .shared_dir = "shared"};
    bool busy;
    if (!lock_device(&pooled, "UDID", &busy, err, sizeof(err))) return 1;
    if (lock_device(&external, "UDID", &busy, err, sizeof(err)) || !busy) return 2;
    sim_pool_set_state(&pooled, APKSIM_SIM_DIET, true);
    close(pooled.shared_fd);
    close(pooled.lock_fd);
    if (!lock_device(&external, "UDID", &busy, err, sizeof(err))) return 3;
    if (lock_device(&pooled, "UDID", &busy, err, sizeof(err)) || !busy) return 4;
    if (!sim_pool_state(&external, APKSIM_SIM_DIET)) return 6;
    sim_pool_set_state(&external, APKSIM_SIM_DIET, false);
    close(external.lock_fd);
    if (!lock_device(&pooled, "UDID", &busy, err, sizeof(err))) return 5;
    if (sim_pool_state(&pooled, APKSIM_SIM_DIET)) return 7;
    close(pooled.shared_fd);
    close(pooled.lock_fd);
    return 0;
  }
  if (strcmp(argv[1], "run")) {
    bool ok = true;
    if (!strcmp(argv[1], "keep")) ok = sim_diet_parse_keep(argv[2], &keep, err, sizeof(err));
    else if (!strcmp(argv[1], "binary")) keep = sim_diet_needed_by_binary(argv[2]);
    else keep = !strcmp(argv[1], "key") ? sim_diet_needed_by(argv[2]) : sim_diet_for_permission(argv[2]);
    printf("%s", ok ? sim_diet_names(keep, names, sizeof(names)) : err);
    return 0;
  }
  ApksimSimPool pool = {.shared_fd = -1, .pool_dir = "/pool", .udid = "UDID"};
  (void)argc;
  snprintf(pool.runtime_root, sizeof(pool.runtime_root), "%s", argv[2]);
  pool.lock_fd = open(argv[3], O_RDWR | O_CREAT, 0600);
  char buf[16] = "";
  if (read(pool.lock_fd, buf, 15) > 0) pool.state = (unsigned)strtoul(buf, NULL, 10);
  bool full = !strcmp(argv[5], "full");
  sim_diet_parse_keep(argv[6], &keep, err, sizeof(err));
  if (!boot_device(&pool, atoi(argv[4]), full, keep, err, sizeof(err))) { puts(err); return 1; }
  if (!full && !sim_pool_state(&pool, APKSIM_SIM_DIET_DONE)) {  // as main.m
    if (sim_diet_apply(&pool, sim_pool_kept(&pool))) sim_pool_set_state(&pool, APKSIM_SIM_DIET_DONE, true);
  }
  printf("%d %s", sim_pool_state(&pool, APKSIM_SIM_DIET), sim_diet_names(sim_pool_kept(&pool), names, sizeof(names)));
  return 0;
}
"""

# A simulator: `loaded` has the labels launchd runs, and the override file is read at its boot. How it fails is in `mode`.
SIMULATOR = r"""#!@PYTHON@ -S
import os, plistlib, sys, time
d = "@DIR@"; words = sys.argv[4:]; args = words[3:] if words[0] == "spawn" else words
store = d + "/com.apple.CoreSimulator.SimDevice.UDID/disabled.plist"
read = lambda name: open(f"{d}/{name}").read().split("\n") if os.path.exists(f"{d}/{name}") else []
mode = read("mode")
with open(d + "/calls", "a") as f: f.write(" ".join(os.path.basename(a) for a in args[:3] if a != "UDID") + "\n")
def overrides(): return plistlib.load(open(store, "rb")) if os.path.exists(store) and "forgets" not in mode else {}
def write(labels):
    with open(d + "/loaded.new", "w") as f: f.write("\n".join(labels))
    os.replace(d + "/loaded.new", d + "/loaded")
if args[0] == "boot": write([l for l in read("services") if not overrides().get(l)])
elif args[0] == "bootstatus":
    if "needs com.apple.assetsd" in mode and "com.apple.assetsd" not in read("loaded"): time.sleep(30)
elif args[0] == "list":
    if "silent" in mode: time.sleep(30)
    print("PID\tStatus\tLabel"); [print(f"{i}\t0\t{l}") for i, l in enumerate(read("loaded"))]
elif args[0] == "unload":
    assert args[1] == "-w"
    if "unload hangs" in mode: time.sleep(30)
    gone = {plistlib.load(open(p, "rb"))["Label"] for p in args[2:]}
    if "unload leaves some" in mode: gone = set(sorted(gone)[3:])
    write([l for l in read("loaded") if l not in gone])
elif args[0] == "bootout":
    label = args[1].split("/")[1]
    if "refuses " + label in mode: sys.exit("Boot-out failed: 5: Input/output error")
    import fcntl
    with open(d + "/lock", "w") as f: fcntl.flock(f, fcntl.LOCK_EX); write([l for l in read("loaded") if l != label])
elif args[0] == "print-disabled":
    print("\tdisabled services = {"); [print(f'\t\t"{l}" => {"disabled" if off else "enabled"}') for l, off in ([(l, True) for l in read("stuck")] or overrides().items())]; print("\t}")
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
        raise SystemExit(f"ios-install-check: no definition of {name}")
    return m.group(0)


class Checks:
    def __init__(self):
        self.failed = 0

    def check(self, ok, what, detail=""):
        print(f"{'ok  ' if ok else 'FAIL'} {what}" + (f": {detail}" if detail and not ok else ""))
        self.failed += not ok


def client_waits(name: str, commands: list) -> list:
    """Read the clients' actual socket timeouts without connecting to anything."""
    script = str(ROOT / "scripts" / name)
    with patch("socket.create_connection") as connect, redirect_stdout(io.StringIO()):
        sock = connect.return_value
        sock.__enter__.return_value = sock
        sock.recv.return_value = b"ok\n"
        sock.makefile.return_value.readline.return_value = "ok\n"
        if name == "drive.py":
            with patch.object(sys, "argv", [script, "1234", *commands]), patch.dict(os.environ, APKSIM_CONTROL_TOKEN_FILE=""):
                runpy.run_path(script)
        elif name == "ctl.py":
            main = runpy.run_path(script)["main"]
            with patch.dict(main.__globals__, instances=lambda: [(1, 1234)]):
                main([";".join(commands)])
        else:
            ctl_ok = runpy.run_path(script)["ctl_ok"]
            for cmd in commands:
                ctl_ok(1234, cmd)
        return [call.args[0] for call in sock.settimeout.call_args_list[-len(commands):]]


def check_limits(c: Checks):
    c.check(not ios_limits.not_counted(), "every limit is in the E2E scripts' sum or named as not part of it", str(ios_limits.not_counted()))
    known = ios_limits.limits()
    c.check(ios_limits.ELSEWHERE <= set(known), "and none of those names is out of date", str(ios_limits.ELSEWHERE - set(known)))
    controls = (CORESIM / "sim_controls.m").read_text(encoding="utf-8")
    silent = [s for s in re.findall(r'"(error: simctl [^"]*)"', controls) if "%s" not in s.split("failed")[-1]]
    c.check(not silent, "every reply about a failed simctl call says how it ended", str(silent))
    # Queue, container lookup and terminate share the control budget. Unzip has its own limit,
    # then the app gets a new launch budget and time to show its window.
    archive = (COMMON / "ios_archive.m").read_text(encoding="utf-8")
    unzip = cut(archive, "apksim_safe_unzip")
    unzip_ms = int(re.search(r"apksim_spawn_run\(argv, NULL, NULL, (\d+),", unzip)[1])
    control = known["SIM_CONTROL_MS"]
    restart = control + known["SIM_RELAUNCH_MS"] + known["SIM_APP_REPLY_MS"]
    budgets = {"ping": control, "restart": restart, "import-data /a.zip": restart + unzip_ms}
    for name in ("ctl.py", "drive.py", "ios-macos-e2e-check.py"):
        waits = client_waits(name, list(budgets))
        assert len(waits) == len(budgets), (name, waits)
        for (cmd, budget), seconds in zip(budgets.items(), waits):
            c.check(seconds * 1000 >= budget + ios_limits.REPLY_MARGIN_SECONDS * 1000,
                    f"{name} allows time for {cmd} and its reply", f"{seconds} s for {budget} ms")
    for name in ("sim_pool.m", "sim_diet.c", "sim_controls.m", "sim_capture.m", "sim_input.m"):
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
    assert code.count('"/bin/ps"') == 1
    code = code.replace('"/bin/ps"', f'"{tmp}/ps"')
    harness = tmp / "harness.c"
    if sys.platform == "darwin":
        harness = tmp / "harness.m"
        code = '#import <Foundation/Foundation.h>\n' + cut(text, "app_list_error") + code
    else:
        # Linux has no Foundation. Stand in for the plist reader with the absent-app fixture.
        code = r'''
static const char *app_list_error(const char *text, const char *bundle_id) {
  return text && !strcmp(text, "{ \"other.app\" = {}; }\n") ? NULL : "not confirmed";
}
''' + code
    harness.write_text(HARNESS.replace("@CUT@", code), encoding="utf-8")
    # The same limits, short. In front of the real header, whose include guard then leaves that one out.
    short = (CORESIM / "sim_limits.h").read_text(encoding="utf-8")
    short = re.sub(r"^(#define SIM_\w+_MS) (\d+)", lambda m: f"{m[1]} {2000 if 'LIMIT' in m[1] or 'CONTROL' in m[1] else 1000}", short, flags=re.M)
    short = re.sub(r"^(#define SIM_DIET_\w+_MS) \d+", r"\1 20000", short, flags=re.M)  # many calls of a slower stand-in
    short = re.sub(r"^(#define SIM_DIET_(?:LIST|BATCH)_MS) \d+", r"\1 5000", short, flags=re.M)  # two checks wait for these
    # Only check_diet boots: on a busy machine its stand-in, a Python script, takes seconds to start. One check waits for the slim one.
    short = re.sub(r"^(#define SIM_(?:BOOT|BOOTSTATUS|SHUTDOWN|READY_LIMIT)_MS) \d+", r"\1 20000", short, flags=re.M)
    short = re.sub(r"^(#define SIM_SLIM_BOOTSTATUS_MS) \d+", r"\1 5000", short, flags=re.M)
    (tmp / "short_limits.h").write_text(short, encoding="utf-8")
    source, flags = archive_check.portable_source(tmp)
    if sys.platform == "darwin":
        flags.extend(["-framework", "Foundation"])
    binary = tmp / "harness"
    subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-pthread",
                    "-include", str(tmp / "short_limits.h"), "-I", str(COMMON), "-I", str(CORESIM), *flags,
                    str(harness), str(source), str(CORESIM / "sim_install.c"), "-o", str(binary)], check=True)
    (tmp / "simctl").write_text(SIMCTL.replace("@DIR@", str(tmp)))
    (tmp / "simctl").chmod(0o755)
    (tmp / "ps").write_text(f'#!/bin/sh\ncat "{tmp}/processes"\n')
    (tmp / "ps").chmod(0o755)
    (tmp / "processes").write_text("")
    return binary


def build_controls(tmp: Path):
    """After build(), which writes the short limits: 2 s for a command, 1 s of it in the queue, 1 s for a relaunch."""
    pool, controls = ((CORESIM / name).read_text(encoding="utf-8") for name in ("sim_pool.m", "sim_controls.m"))
    code = [cut(pool, name) for name in ("sim_pool_limit_calls", "sim_pool_time_left", "sim_pool_offline",
                                          "sim_pool_set_offline", "sim_pool_has_shim", "sim_pool_ca_cert_path")]
    code.extend(cut(controls, name) for name in ("rest_after_verb", "rest_after_two", "network_at_launch", "launch_app",
                                                "network_live", "network_command"))
    struct = re.search(r"^struct ApksimSimControls \{.*?^\};", controls, re.M | re.S).group()
    source = CONTROLS.replace("@STRUCT@", struct).replace("@CUT@", "\n".join(code))
    (tmp / "controls.c").write_text(source.replace("@HANDLE@", cut(controls, "sim_controls_handle_command")))
    subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-pthread", "-include", str(tmp / "short_limits.h"), "-I", str(COMMON),
                    "-I", str(CORESIM), str(tmp / "controls.c"), "-o", str(tmp / "controls")], check=True)


def check_network(c: Checks, tmp: Path):
    def run(*steps):
        return subprocess.run([str(tmp / "controls"), "network", *steps], capture_output=True, text=True,
                              timeout=10, check=True).stdout.splitlines()

    normal = "mode=online proxy=none ca=none"
    out = run("timeout", "network offline", "-", "network status", "lost", "network online", "-", "network",
              "ok", "network online", "-", "network status")
    c.check(out[0].startswith("network offline -> error: the app did not answer")
            and out[1] == out[3] == "mode=unknown proxy=none ca=none" and out[2].startswith("network online -> error:")
            and out[4:] == ["network online -> ok", normal],
            "after a late offline command, online needs an answer even after another lost reply", out)

    out = run("timeout", "network proxy test:80", "ok", "network offline", "-", "network status",
              "timeout", "network proxy off", "-", "network", "ok", "network proxy none", "-", "network")
    c.check(out[0].startswith("network proxy test:80 -> error:") and out[1] == "network offline -> ok"
            and out[2] == out[4] == "mode=offline proxy=unknown ca=none" and out[3].startswith("network proxy off -> error:")
            and out[5:] == ["network proxy none -> ok", "mode=offline proxy=none ca=none"],
            "proxy off also needs an answer, independently of an acknowledged mode change", out)

    for answer in ("absent", "error: no network hooks"):
        out = run(answer, "network offline", answer, "network proxy test:80", "-", "network", answer, "network online",
                  answer, "network proxy off", "-", "network")
        c.check(all("no network hooks" in line for line in out[:2]) and out[2:] == [normal, "ok", "ok", normal],
                f"without hooks the app stays online with no proxy ({answer})", out)

    out = run("lost", "network offline", "timeout", "network proxy test:80", "-", "network", "-", "restart", "-", "network")
    c.check(out[2:] == ["mode=unknown proxy=unknown ca=none", "mode=offline proxy=test:80 ca=none"],
            "a new app starts with the requested settings even after a lost reply", out)

    out = run("error: no network hooks", "network offline", "failed", "restart", "ok", "network online")
    c.check(out[1:] == ["launch failed", "network online -> ok"],
            "a failed launch cannot leave the previous app's online shortcut in place", out)
    out = run("absent", "network offline", "-", "restart", "-", "network")
    c.check(out[1:] == [normal], "without the shim a restart cannot enforce offline mode", out)

    out = run("ok", "network ca old.pem", "failed", "network ca new.pem", "-", "restart", "-", "network status")
    c.check(out == ["ok", "error: configuration failed", "mode=online proxy=none ca=old.pem"],
            "network status keeps the confirmed certificate across a restart", out)

    out = run("ok", "network proxy test:80", "error: refused", "network proxy off", "failed", "network ca a path", "-", "network")
    c.check(out == ["network proxy test:80 -> ok", "network proxy off -> error: refused",
                    "error: configuration failed", "mode=online proxy=test:80 ca=none"],
            "a refusal does not publish the requested proxy or certificate as applied", out)


def check_queue(c: Checks, tmp: Path):
    def send(*args):
        out = subprocess.run([str(tmp / "controls"), *args], capture_output=True, text=True, timeout=30).stdout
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


def check_diet(c: Checks, tmp: Path):
    """After build(), which writes the short limits and the archive source."""
    dir = tmp / "diet"
    dir.mkdir()
    pool = (CORESIM / "sim_pool.m").read_text(encoding="utf-8")
    code = "\n".join(cut(pool, name) for name in (
        "pool_err", "sim_pool_limit_calls", "sim_pool_time_left", "simctl_why", "sim_pool_simctl", "sim_pool_simctl_why", "install_simctl",
        "install_pause_ms", "install_now_ms", "install_log", "install_host", "sim_pool_state", "sim_pool_set_state", "sim_pool_kept",
        "claim_lock", "lock_device", "sim_pool_udid", "sim_pool_runtime_root", "shut_down", "start_boot", "wait_booted", "boot_device"))
    (dir / "diet.c").write_text(DIET.replace("@CUT@", code.replace('"/usr/bin/xcrun"', f'"{dir}/simctl"')), encoding="utf-8")
    flags = ["-I", str(next((tmp / "sdk").rglob("crt_externs.h")).parent)] if sys.platform != "darwin" else []  # as portable_source
    subprocess.run(["clang", "-O1", "-g", "-D_GNU_SOURCE", "-Wall", "-Wextra", "-pthread", "-fsanitize=address,undefined", "-fno-sanitize-recover=all",
                    "-include", str(tmp / "short_limits.h"), f'-DSIM_OVERRIDES_ROOT="{dir}"', "-I", str(COMMON), "-I", str(CORESIM), *flags,
                    str(dir / "diet.c"), str(CORESIM / "sim_diet.c"), str(CORESIM / "sim_install.c"), str(tmp / "ios_archive.c"), "-o", str(dir / "run")], check=True)
    (dir / "local").mkdir()
    (dir / "shared").mkdir()
    subprocess.run([str(dir / "run"), "locks"], cwd=dir, check=True)
    (dir / "simctl").write_text(SIMULATOR.replace("@PYTHON@", sys.executable).replace("@DIR@", str(dir)))
    (dir / "simctl").chmod(0o755)
    source = (CORESIM / "sim_diet.c").read_text(encoding="utf-8")
    rows = re.findall(r'^    \{([^"]*), "([^"]+)", (?:NULL|"([^"]+)")\},', source, re.M)
    ours = ["com.apple." + label for _, label, _ in rows]
    c.check(len(ours) > 100 and len(set(ours)) == len(ours), "the services are a list without doubles", str(len(ours)))
    alone = ["com.apple.tipsd"]  # as if it had no job file: a runtime can lack one
    root = dir / "root/System/Library"
    for _, label, file in rows:
        if "com.apple." + label not in alone:
            path = root / ("NanoLaunchDaemons" if label == "companionappd" else "LaunchDaemons") / (file or f"com.apple.{label}.plist")
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(plistlib.dumps({"Label": "com.apple." + label}))
    needed = ["com.apple.PosterBoard", "com.apple.SpringBoard", "com.apple.apsd", "com.apple.locationd"]
    (dir / "services").write_text("\n".join(needed + ours))
    store = dir / "com.apple.CoreSimulator.SimDevice.UDID/disabled.plist"

    def say(*args):
        return subprocess.run([str(dir / "run"), *args], capture_output=True, text=True, timeout=10).stdout

    def start(booted, profile="diet", keep="", mode="", new=False):
        if new:
            for name in ("loaded", "state", "stuck"):
                (dir / name).unlink(missing_ok=True)
            shutil.rmtree(store.parent, ignore_errors=True)
        (dir / "mode").write_text(mode)
        (dir / "calls").unlink(missing_ok=True)
        r = subprocess.run([str(dir / "run"), "run", str(dir / "root"), str(dir / "state"), str(int(booted)), profile, keep],
                           capture_output=True, text=True, timeout=60)
        calls = (dir / "calls").read_text().splitlines() if (dir / "calls").exists() else []
        calls = [call for call in calls if call.split()[0] not in ("bootstatus", "listapps")]
        return r.stdout, calls, r.stderr, set((dir / "loaded").read_text().split("\n")) if (dir / "loaded").exists() else set()

    def labels(group):
        return {"com.apple." + label for groups, label, _ in rows if f"G({group})" in groups}

    out, calls, log, on = start(False, new=True)
    c.check(out == "1 " and calls == ["boot", "list"] and on == set(needed), "a new simulator boots without the services: one question, nothing to stop", f"{out} {calls} {log}")
    c.check(f"{len(ours) - 1} of {len(ours) - 1} background services are off ({len(ours) - 1} since before the boot, 0 stopped now)" in log, "and the log says so", log)
    out, calls, log, on = start(True)
    c.check(out == "1 " and not calls and not log, "the next launch in that simulator asks nothing", f"{out} {calls} {log}")
    out, calls, log, on = start(False)
    c.check(calls == ["boot", "list"] and on == set(needed), "and after a restart of the simulator they are still off", f"{calls} {log}")

    store.write_bytes(plistlib.dumps({**plistlib.loads(store.read_bytes()), "com.apple.PosterBoard": True, "com.example.own": True}))
    out, calls, log, on = start(True)
    c.check(calls == ["shutdown", "boot", "list"] and on == set(needed) and plistlib.loads(store.read_bytes()).get("com.example.own"),
            "an earlier diet's wallpaper override is removed without changing unrelated overrides", f"{calls} {log}")
    out, calls, log, on = start(True)
    c.check(not calls, "the wallpaper repair needs only one restart", str(calls))

    # The per-user state can be cleaned up separately from launchd's override file.
    for profile in ("diet", "full"):
        for booted in (False, True):
            start(False, new=True)
            (dir / "state").unlink()
            store.write_bytes(plistlib.dumps({**plistlib.loads(store.read_bytes()), "com.apple.PosterBoard": True, "com.example.own": True}))
            (dir / "loaded").write_text("\n".join(needed[1:]))
            out, calls, log, on = start(booted, profile=profile)
            expected = set(needed if profile == "diet" else needed + ours)
            c.check(on == expected and calls.count("boot") == 1 and calls.count("shutdown") == int(booted)
                    and plistlib.loads(store.read_bytes()).get("com.example.own"),
                    f"{profile} restores wallpaper without state (booted={booted})", f"{calls} {log} {on ^ expected}")

    out, calls, log, on = start(False, mode="forgets", new=True)
    unloads = [call for call in calls if call.startswith("unload")]
    singles = sorted(call for call in calls if call.startswith("bootout"))
    c.check(len(unloads) == 1 and singles == ["bootout " + label for label in sorted(alone)] and on == set(needed),
            "where overrides do not last, one call stops all that have a job file, and single ones the rest", f"{calls} {log}")
    c.check(f"{len(ours)} of {len(ours)} background services are off (0 since before the boot, {len(ours)} stopped now)" in log, "counted as stopped now", log)
    out, calls, log, on = start(True, mode="forgets")
    c.check(not calls, "and a later launch in the same boot does not do it again", str(calls))

    bad = sorted(set(ours) - set(alone))[:3]
    out, calls, log, on = start(False, mode=f"forgets\nunload leaves some\nrefuses {bad[0]}", new=True)
    c.check(on == {*needed, bad[0]} and sum(call.startswith("bootout") for call in calls) == 4, "what the one call leaves is stopped one by one", f"{calls} {on - set(needed)}")
    c.check("1 services still run: " + bad[0] in log and "Input/output error" in log and f"{len(ours) - 1} stopped now" in log,
            "and one that does not stop is reported, with the reason, and not counted", log)
    out, calls, log, on = start(False, mode="forgets\nunload hangs", new=True)
    c.check(on == set(needed) and "no answer in" in log and f"{len(ours)} stopped now" in log, "a one call that hangs is followed by single ones", f"{len(on)} {log}")
    out, calls, log, on = start(False, mode="silent", new=True)
    c.check("does not say which services it runs" in log and "services are off" not in log, "a simulator that does not answer is not reported as slim", log)
    out, calls, log, on = start(True)
    c.check(calls == ["list"] and "services are off" in log, "and the next launch asks again", f"{calls} {log}")

    out, calls, log, on = start(False, keep="photos", new=True)
    c.check(out == "1 photos" and on == set(needed) | labels("PHOTOS"), "--ios-keep photos keeps those services", f"{out} {on - set(needed)}")
    out, calls, log, on = start(True)
    c.check(out == "1 photos" and not calls, "a run that does not need them leaves them on, without a restart", f"{out} {calls}")
    out, calls, log, on = start(True, keep="contacts")
    c.check(out == "1 photos,contacts" and calls == ["shutdown", "boot", "list"] and on == set(needed) | labels("PHOTOS") | labels("CONTACTS")
            and "restarting the simulator: contacts was off" in log, "one that needs more restarts it once", f"{out} {calls} {log}")
    store.write_bytes(plistlib.dumps({**plistlib.loads(store.read_bytes()), "com.example.own": True, "com.apple.apsd": False}))
    out, calls, log, on = start(True, profile="full")
    c.check(out == "0 " and calls == ["shutdown", "boot", "print-disabled system"] and on == set(needed + ours),
            "--ios-profile full brings every service back in the same simulator", f"{out} {calls} {log}")
    c.check(plistlib.loads(store.read_bytes()) == {"com.example.own": True, "com.apple.apsd": False}, "and touches no other override", str(store.read_bytes()))
    out, calls, log, on = start(True, profile="full")
    c.check(out == "0 " and not calls, "once", f"{out} {calls}")
    out, calls, log, on = start(True, keep="health")
    c.check(out == "1 health" and calls[0] == "list" and "shutdown" not in calls and on == set(needed) | labels("HEALTH"),
            "a diet after that needs no restart", f"{out} {calls} {log}")
    (dir / "stuck").write_text("com.apple.assetsd")
    out, calls, log, on = start(True, profile="full")
    c.check(out == "1 health" and "1 background services are still off after the restart" in log, "a full run that does not get them back says so", f"{out} {log}")
    (dir / "stuck").unlink()
    out, calls, log, on = start(True, profile="full")
    c.check(out == "0 " and calls[0] == "shutdown", "and the next one tries again", f"{out} {calls}")
    start(False, new=True)
    store.write_text("bplist00")
    out, calls, log, on = start(False, mode="forgets")
    c.check("cannot write the simulator's list of disabled services" in log and store.read_text() == "bplist00" and on == set(needed),
            "a list in a form we do not know is left alone, and the services are stopped after the boot", log)
    (dir / "state").write_text("3\n")  # of the release before: booted out, without overrides
    (dir / "loaded").write_text("\n".join(needed + ours[20:]))
    store.unlink()
    out, calls, log, on = start(True)
    c.check(sum(call.startswith("unload") for call in calls) == 1 and on == set(needed), "a simulator that an earlier release left is finished in place", f"{calls} {log}")

    out, calls, log, on = start(False, mode="needs com.apple.assetsd", new=True)
    c.check(out == "1 " and [call.split()[0] for call in calls] == ["boot", "shutdown", "boot", "list", "unload", "list", "disable", "bootout", "list"]
            and on == set(needed) and "did not boot without its background services (no answer in" in log,
            "a simulator that hangs without one of the services boots with all, which are stopped then", f"{out} {calls} {log}")
    store.write_bytes(plistlib.dumps({label: True for label in ours}))  # as the unload -w leaves it
    out, calls, log, on = start(False, mode="needs com.apple.assetsd", keep="photos")
    c.check(out == "1 photos" and calls[:2] == ["boot", "list"] and on == set(needed) | labels("PHOTOS") and "did not boot" not in log,
            "and does so at once from then on", f"{out} {calls} {log}")

    c.check(say("keep", "push,photos,store") == "photos,store" and say("keep", "") == "" and say("keep", "photo").startswith("--ios-keep: unknown service 'photo'; it takes widgets,"),
            "--ios-keep knows its names, and those of what is never off", say("keep", "photo"))
    c.check([say("key", k) for k in ("NSPhotoLibraryAddUsageDescription", "NSHealthShareUsageDescription", "NSLocationWhenInUseUsageDescription")] == ["photos", "health", ""]
            and say("permission", "reminders") == "calendar", "an app's own usage texts keep what it uses")

    def image(*libraries):  # a Mach-O executable of 64 bits, as far as its load commands
        commands = struct.pack("<II16x", 0x1B, 24)  # LC_UUID
        for kind, name in libraries:
            path = f"/System/Library/Frameworks/{name}.framework/{name}".encode() + b"\0"
            path += b"\0" * (-len(path) % 8)
            commands += struct.pack("<IIIIII", kind, 24 + len(path), 24, 0, 0, 0) + path
        return struct.pack("<8I", 0xFEEDFACF, 0x0100000C, 0, 2, len(libraries) + 1, len(commands), 0, 0) + commands

    linked, weak = 0xC, 0x80000018
    photos, plain = image((linked, "UIKit"), (linked, "PhotosUI"), (weak, "WatchConnectivity")), image((linked, "UIKit"), (linked, "Photos"))
    fat = struct.pack(">II", 0xCAFEBABE, 2) + b"".join(struct.pack(">5I", 0, 0, at, len(part), 3) for at, part in ((48, plain), (48 + len(plain), photos)))
    found = {}
    for name, data in {"thin": photos, "universal": fat + plain + photos, "plain": plain, "cut": photos[:-30], "bad size": photos[:60] + b"\0" * 4 + photos[64:],
                       "cut header": fat[:33], "text": b"#!/bin/sh\n" * 9, "empty": b""}.items():
        (dir / "binary").write_bytes(data)
        found[name] = say("binary", str(dir / "binary"))
    c.check(found == {"thin": "photos,watch", "universal": "photos,watch", "plain": "", "cut": "photos", "bad size": "", "cut header": "", "text": "", "empty": ""}
            and say("binary", str(dir)) == "", "so do the frameworks it links whose screens ask for no permission", str(found))


def check_installs_and_launches(c: Checks, tmp: Path):
    binary = build(tmp)

    def install(steps: dict, fresh=0, created=0):
        return harness(steps, fresh, created)

    def harness(steps: dict, *args):
        for name in ("calls", "install", "uninstall", "listapps", "get_app_container", "terminate", "launch", "openurl", "spawn", "keychain", "launched-ca"):
            (tmp / name).unlink(missing_ok=True)
        for verb, lines in steps.items():
            (tmp / verb).write_text("\n".join(lines) + "\n")
        r = subprocess.run([str(binary), *map(str, args)], capture_output=True, text=True, timeout=60)
        return r.stdout.strip(), (tmp / "calls").read_text().split(), r.stderr

    # Use the real pool and inspect the environment passed to the next launch, independent of the status reply.
    launch = 'echo "${SIMCTL_CHILD_APKSIM_IOS_CA_CERT:-none}" > launched-ca; echo an.app: 4711'
    for previous, step, expected in (("", "exit 5", "none"), ("old.pem", HANG, "old.pem"), ("old.pem", "exit 0", "new.pem")):
        steps = (["exit 0"] if previous else []) + [step]
        out, calls, _ = harness({"keychain": steps, "launch": [launch]}, "ca", previous)
        actual = (tmp / "launched-ca").read_text().strip()
        c.check(actual == expected and calls == ["keychain"] * len(steps) + ["launch"]
                and (out == "ok" if expected == "new.pem" else out.startswith("no simctl keychain add-root-cert failed:")),
                f"after keychain {'timeout' if step == HANG else step} the next launch gets {expected}", f"{out} {calls} {actual}")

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
    absent = """echo '{ "other.app" = {}; }'"""
    present = """echo '{ "AN.APP" = {}; }'"""
    probe = ["terminate", "uninstall", "listapps"]
    for listing in (present, "echo '{'", "echo '// warning'", "exit 0", absent + "; exit 5", "kill -9 $$"):
        out, calls, _ = install({"uninstall": ["echo busy; exit 5"], "listapps": [listing]}, fresh=1)
        c.check(out.startswith("no --fresh could not confirm app removal: uninstall: exit status 5: busy") and calls == probe,
                f"--fresh refuses an installed app or inconclusive list ({listing})", f"{out} {calls}")
    out, calls, _ = install({"uninstall": [HANG], "get_app_container": [HANG], "listapps": [HANG]}, fresh=1)
    c.check(calls == probe and out.startswith("no --fresh") and out.count("no answer in 1 s") == 2,
            "--fresh never installs over old data after both removal and verification time out", f"{out} {calls}")
    out, calls, _ = install({"uninstall": ["exit 2"], "listapps": [absent]}, fresh=1)
    c.check(out == "ok" and calls == probe + ["install"], "--fresh installs when the app is confirmed absent", f"{out} {calls}")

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
    first, second, elapsed, third, _ = out.split(";")
    # Charge the actual first timeout, termination grace and scheduling delay. At the 1 ms floor the
    # second child may not even reach the line that records its call before it is stopped.
    left = max(1, 1500 - int(elapsed))
    c.check(first == third == "-1 no answer in 1 s: Installing" and 1 <= left <= 500
            and second.startswith(f"-1 no answer in {left / 1000:.3g} s"),
            "the calls of a control command share its time, and later ones have their own again", out)


    check_stuck_spotlight(c, tmp, harness)


def check_stuck_spotlight(c: Checks, tmp: Path, harness):
    """A launch that gets its answer only when the process it waits behind has ended, among others that have to stay."""
    proxy = "xpcproxy_sim UIKitApplication:com.apple.Spotlight[1a2b][rb-legacy]"
    lines = {"stuck": (21, proxy), "another simulator's": (22, proxy), "already the app": (21, "/RuntimeRoot/Applications/Spotlight.app/Spotlight"),
             "another app's": (21, "xpcproxy_sim UIKitApplication:an.app[1a2b][rb-legacy]"), "not launchd's": (1, proxy)}
    running = {name: subprocess.Popen(["sleep", "60"]) for name in lines}
    threading.Thread(target=running["stuck"].wait, daemon=True).start()  # or it would still have a pid for `kill -0`
    try:
        listed = [(running[name].pid, parent, command) for name, (parent, command) in lines.items()]
        listed += [(22, 1, "launchd_sim /Devices/OTHER/data/var/run/launchd_bootstrap.plist"), (21, 1, "launchd_sim /Devices/UDID/data/var/run/launchd_bootstrap.plist")]
        (tmp / "processes").write_text("".join(f"{pid:5} {parent:5} {command}\n" for pid, parent, command in listed))
        pid = running["stuck"].pid
        out, calls, log = harness({"launch": [f"while kill -0 {pid} 2>/dev/null; do sleep 0.1; done; echo an.app: 4711"]}, "launch", "", 0)
        ended = [name for name, p in running.items() if p.poll() is not None]
        c.check(out == "ok 4711" and ended == ["stuck"] and log.count("start of Spotlight") == 1 and f"(pid {pid})" in log,
                "a launch that waits behind Spotlight's start ends that process, and no other", f"{out} {calls} {ended} {log}")
    finally:
        (tmp / "processes").write_text("")
        for p in running.values():
            p.kill()
            p.wait()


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
        check_diet(c, tmp)
        build_controls(tmp)
        check_network(c, tmp)
        check_queue(c, tmp)
    print(f"ios-install-check: {'PASS' if not c.failed else f'{c.failed} FAILED'}")
    return 1 if c.failed else 0


if __name__ == "__main__":
    sys.exit(main())
