#!/usr/bin/env python3
"""Uses the built apps as their flows say, on one runner, and writes what came of each task to OUT/NAME.json with the pictures in OUT/NAME/.

  run.py --runner linux   --builds DIR --out DIR [-j N] [APP...]      in the image of the Linux runner (apksim-ios-linux)
  run.py --runner coresim --builds DIR --out DIR [APP...]             on a Mac with Xcode: Apple's simulator, one app after the other
         --platform iphoneos    the build for the device, which only the Linux runner takes

Both run the very same file, the build for the simulator, unless --platform says otherwise. An attempt with a failure is followed by a second one from
the start, on both runners alike, and the report says so when only the second one passed. The exit status is 0 when every app was tried: a failed task
is a result. It is 1 when a flow is wrong, or when something here is. What the app does, its end at the launch too, is never a fault of the flow.
"""
import argparse
import concurrent.futures
import datetime
import importlib.util
import json
import os
import pathlib
import platform as machine
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import traceback
import zipfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import common  # noqa: E402
import driver  # noqa: E402

LINUX_RUNNER = os.environ.get("APKSIM_IOS_RUNNER", "/opt/apksim-ios-linux/apksim-ios-linux")
ALIKE = ["--control", "auto", "--fresh", "--no-network", "--permissions", "allow", "--locale", "en_US", "--timezone", "UTC", "--appearance", "light"]
ATTEMPTS = 2


class Linux:
    name, start_seconds, limit = "linux", 90, 420

    def __init__(self, command=None):
        self.command = command or [LINUX_RUNNER]

    def about(self):
        return {"image": os.environ.get("REALAPPS_IMAGE", ""), "machine": machine.machine()}

    def launch(self, app, file, state, log):
        return driver.Channel([*self.command, *ALIKE, "--state", state, file], log, self.start_seconds)

    def launched_twice(self, lines):
        return False

    def first_frame(self, lines):
        m = next(filter(None, (re.search(r"\[apksim\] first frame ([\d.]+) ms", x) for x in lines)), None)
        return round(float(m[1])) if m else None

    def memory(self, channel, state, program):
        """The most that the process has had in memory so far, in MB. `restart` starts the count anew: whoever asks keeps the highest."""
        try:
            return int(re.search(r"VmHWM:\s+(\d+)", pathlib.Path(f"/proc/{channel.proc.pid}/status").read_text())[1]) / 1024
        except (OSError, TypeError):
            return None

    def close(self, channel):
        channel.close()

    def crash(self, channel, program, since):
        return channel.last_words() if channel.proc.poll() not in (None, 0) else ""


class CoreSim:
    """The backend that apksim uses on a Mac, as scripts/ios-macos-e2e-check.py does: one simulator for all apps, each of them installed anew."""
    name, limit = "coresim", 1500

    def __init__(self, state):
        sys.path.insert(0, str(common.ROOT / "scripts"))
        spec = importlib.util.spec_from_file_location("ios_macos_e2e_check", common.ROOT / "scripts/ios-macos-e2e-check.py")
        self.e2e = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.e2e)
        self.state, self.start_seconds = state, self.e2e.CORESIM_COLD_START_SECONDS
        self.e2e.build_native_ios_targets()

    def about(self):
        def ask(*command):
            return subprocess.run(command, capture_output=True, text=True, timeout=120).stdout.strip()
        pool = self.state / "ios/pool"
        devices = json.loads(ask("xcrun", "simctl", "--set", pool, "list", "devices", "-j") or "{}").get("devices", {})
        there = [(r.rpartition(".")[2].replace("iOS-", "iOS ").replace("-", "."), d["name"]) for r, ds in devices.items() for d in ds]
        return {"system": there[0][0] if there else "", "device": there[0][1] if there else "", "macos": ask("sw_vers", "-productVersion"),
                "xcode": ask("xcodebuild", "-version").replace("\n", " "), "machine": machine.machine()}

    def launch(self, app, file, state, log):
        command = [common.ROOT / "apksim", "--headless", "--ios-backend", "coresim", "--ios-profile", "diet", *ALIKE, file]
        return driver.Channel(command, log, self.start_seconds, {"APKSIM_HOME": str(self.state)})

    def launched_twice(self, lines):
        """simctl gave no answer for two minutes, and the runner asked it again: the time it gives then is mostly that wait."""
        return any("coresim: warning: launch attempt" in x for x in lines)

    def first_frame(self, lines):
        """From the launch until the app has a window, as the runner tells it: simctl's own time is in it."""
        if self.launched_twice(lines):
            return None
        took = [re.search(rf"\[apksim\] coresim: {what} in ([\d.]+) s", "\n".join(lines)) for what in ("app launched", "app has a window")]
        return round(sum(float(m[1]) for m in took) * 1000) if all(took) else None

    def memory(self, channel, state, program):
        for line in subprocess.run(["ps", "-axo", "rss=,command="], capture_output=True, text=True).stdout.splitlines():
            if program in line and "/Containers/Bundle/Application/" in line:
                return int(line.split()[0]) / 1024
        return None

    def close(self, channel):
        channel.close(self.e2e.CORESIM_SHUTDOWN_SECONDS)

    def crash(self, channel, program, since):
        """The reason in the newest crash report of the app, which macOS writes a moment after the end."""
        time.sleep(3)
        reports = [f for f in pathlib.Path.home().glob(f"Library/Logs/DiagnosticReports/{pathlib.Path(program).name}*.ips") if f.stat().st_mtime > since]
        if not reports:
            return ""
        try:
            r = json.loads(max(reports, key=lambda f: f.stat().st_mtime).read_text(errors="replace").partition("\n")[2])
            return json.dumps({k: r[k] for k in ("exception", "termination", "asi") if k in r})[:600]
        except ValueError:
            return "there is a crash report"

    def end(self):
        self.e2e.delete_sim_pool(self.state)


def program_of(file):
    """NAME.app/PROGRAM, as it is in the path of the running process."""
    with zipfile.ZipFile(file) as z:
        plist = min((n for n in z.namelist() if n.endswith(".app/Info.plist")), key=len)
        return f"{plist.split('/')[-2]}/{plistlib.loads(z.read(plist))['CFBundleExecutable']}"


def load_flow(name):
    spec = importlib.util.spec_from_file_location(f"flow_{name}", common.APPS / name / "flow.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.flow


def not_reached(why):
    return {"status": "not reached", "reason": why, "screen": [], "shot": None, "seconds": 0}


def attempt(runner, app, file, folder, number):
    """One run of the flow from a fresh install."""
    folder.mkdir(parents=True, exist_ok=True)
    ids = [t["id"] for t in app["tasks"]]
    got = {"tasks": {}, "gaps": [], "first_frame_ms": None, "peak_memory_mb": None, "launched_twice": False,
           "flow_error": "", "start_error": "", "stopped": "", "crash": ""}
    log, program, since, channel, done, peak = folder / "log.txt", program_of(file), time.time(), None, threading.Event(), [0]
    began = time.monotonic()

    def not_started(e):
        got["start_error"] = str(e)
        got["tasks"] = {i: not_reached("the app did not start") for i in ids}
        got["crash"] = runner.crash(channel, program, since) if channel or runner.name == "coresim" else ""
        got["seconds"] = round(time.monotonic() - began, 1)
        return got
    with tempfile.TemporaryDirectory(prefix="realapps-", ignore_cleanup_errors=True) as state:
        try:
            channel = runner.launch(app, file, state, log)
        except driver.Ended as e:
            return not_started(e)

        def watch():
            while not done.wait(0.5 if runner.name == "linux" else 2):
                peak[0] = max(peak[0], runner.memory(channel, state, program) or 0)
        try:
            threading.Thread(target=watch, daemon=True).start()
            on = driver.App(channel, ids, str(folder), float(os.environ.get("APKSIM_TEST_SLOW", "1")), float(os.environ.get("REALAPPS_LIMIT") or runner.limit))
            try:
                on._settle()
                on.nodes()  # it is up when it can say what is on its screen
                on.shot("start")
            except driver.Failure as e:
                return not_started(e)
            try:
                load_flow(app["name"])(on)
                if missing := [i for i in ids if i not in on._results]:
                    raise driver.Faulty(f"the flow ended without {', '.join(missing)}")
            except driver.Failure as e:
                if not any(r["status"] == "fail" for r in on._results.values()):  # the app's doing all the same, and the tasks after it are not reached
                    got["stopped"] = f"between the tasks: {e}"
            except Exception as e:
                got["flow_error"] = str(e) if isinstance(e, driver.Faulty) else "".join(traceback.format_exception(e)[-3:])
            got["tasks"] = {i: on._results.get(i) or not_reached("the flow ended before") for i in ids}
            if got["stopped"] or any(r["status"] == "fail" for r in on._results.values()):
                try:
                    channel.send("ping", 30)
                except driver.Ended:
                    got["crash"] = runner.crash(channel, program, since)
            try:
                if runner.name == "linux" and (gaps := channel.send("gaps", 30)) != "none":
                    got["gaps"] = gaps.split("; ")
                peak[0] = max(peak[0], runner.memory(channel, state, program) or 0)
                channel.send("quit", 60)
                channel.proc.wait(60)
            except (driver.Ended, subprocess.TimeoutExpired):
                pass
        finally:
            done.set()
            runner.close(channel)
            got["gaps"] = sorted({*got["gaps"], *(x.split("gap: ", 1)[1] for x in channel.lines if "[apksim] gap: " in x)})
    got["first_frame_ms"] = runner.first_frame(channel.lines)
    got["launched_twice"] = runner.launched_twice(channel.lines)
    got["peak_memory_mb"] = round(peak[0]) or None
    got["seconds"] = round(time.monotonic() - began, 1)
    return got


def base(runner, app, platform):
    """What every result has, whatever came of it: report.py counts on it."""
    return {"schema": 1, "app": app["name"], "commit": app["commit"], "runner": runner.name, "platform": platform, "lab_commit": common.git_commit(),
            "run": os.environ.get("REALAPPS_RUN", ""), "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%MZ"), "attempts": 0, "counted": 0,
            "gaps": [], "about": {}}


def run_app(runner, app, builds, out, platform):
    name = app["name"]
    result = base(runner, app, platform)
    build = builds / name / f"{name}.build.json"
    info = json.loads(build.read_text()) if build.exists() else {"commit": None, "builds": {}}
    made = info["builds"].get(platform, {"ok": False, "why": "it was not built"})
    if made["ok"] and info["commit"] != app["commit"]:
        made = {"ok": False, "why": f"the build is of {info['commit']}"}
    if not made["ok"]:
        return {**result, "status": "no build", "reason": made["why"], "tasks": {t["id"]: not_reached("there is no build") for t in app["tasks"]}}
    shutil.rmtree(out / name, ignore_errors=True)
    tries = []
    for n in range(1, ATTEMPTS + 1):
        tries.append(attempt(runner, app, builds / name / common.artifact(name, platform), out / name / str(n), n))
        if tries[-1]["flow_error"] or not tries[-1]["start_error"] and all(t["status"] == "pass" for t in tries[-1]["tasks"].values()):
            break
    # The one that got furthest counts, the earlier of two that are alike; the other is in the file too.
    best = max(range(len(tries)), key=lambda i: (sum(t["status"] == "pass" for t in tries[i]["tasks"].values()), -i))
    got = tries[best]
    for t in got["tasks"].values():
        if t["shot"]:
            t["shot"] = f"{name}/{best + 1}/{t['shot']}"
    status = "faulty flow" if got["flow_error"] else "did not start" if got["start_error"] else "ran"
    return {**result, "attempts": len(tries), "counted": best + 1, "status": status, "reason": got["flow_error"] or got["start_error"] or got["stopped"], **got,
            "gaps": sorted({g for t in tries for g in t["gaps"]}), "others": [t for i, t in enumerate(tries) if i != best]}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--runner", choices=("linux", "coresim"), required=True)
    p.add_argument("--builds", type=pathlib.Path, required=True)
    p.add_argument("--out", type=pathlib.Path, required=True)
    p.add_argument("--platform", choices=common.PLATFORMS, default="iphonesimulator")
    p.add_argument("--command", help=argparse.SUPPRESS)  # a stand-in for the Linux runner, for the self-test
    p.add_argument("-j", type=int, default=1)
    p.add_argument("apps", nargs="*")
    a = p.parse_args()
    if a.runner == "coresim" and (a.j != 1 or a.platform != "iphonesimulator"):
        p.error("coresim takes builds for the simulator, one at a time")
    apps, out, state = common.load(a.apps), a.out.resolve(), None
    out.mkdir(parents=True, exist_ok=True)
    if a.runner == "coresim":
        state = pathlib.Path(tempfile.mkdtemp(prefix="realapps-state-")).resolve()
        runner = CoreSim(state)
    else:
        runner = Linux(a.command.split() if a.command else None)
    wrong = 0

    def one(app):
        try:
            r = run_app(runner, app, a.builds.resolve(), out, a.platform)
            r["about"] = runner.about()
        except Exception:
            r = {**base(runner, app, a.platform), "status": "error", "reason": traceback.format_exc()[-1500:],
                 "tasks": {t["id"]: not_reached("run.py failed") for t in app["tasks"]}}
        common.write_json(out / f"{app['name']}.json", r)  # now, so that the end of this job takes only the apps that are left
        return r
    try:
        with concurrent.futures.ThreadPoolExecutor(a.j) as pool:
            for app, r in zip(apps.values(), pool.map(one, apps.values())):
                wrong += r["status"] in ("faulty flow", "error")
                passed = sum(t["status"] == "pass" for t in r["tasks"].values())
                print(f"{app['name']} on {runner.name} ({a.platform}): {r['status']}, {passed} of {len(r['tasks'])} tasks"
                      + (f", attempt {r['counted']} of {r['attempts']}" if r.get("attempts", 0) > 1 else "") + (f": {r['reason']}" if r.get("reason") else ""))
                for i, t in r["tasks"].items():
                    print(f"  {t['status']:11} {i}" + (f": {t['reason']}" if t["reason"] else ""))
                    if t["status"] == "fail":
                        print("              on screen: " + ", ".join(t["screen"])[:700])
                for g in r.get("gaps", []):
                    print(f"  gap: {g}")
                sys.stdout.flush()
    finally:
        if state:
            runner.end()
            shutil.rmtree(state, ignore_errors=True)
    sys.exit(bool(wrong))


if __name__ == "__main__":
    main()
