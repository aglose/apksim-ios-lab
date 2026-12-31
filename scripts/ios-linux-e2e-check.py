#!/usr/bin/env python3
"""apksim's own tools with real iOS apps on Linux: the launcher, ctl.py, drive.py, mcp.py, crawl.py and `apksim serve` in front
of the Linux runner (experimental/ios-linux-macho), where scripts/ios-full-e2e-check.py has scripts/ios_mock_runner.py.

  scripts/ios-linux-e2e-check.py RUNNER [NAME...]     RUNNER: apksim-ios-linux, or a script that starts it with its arguments;
                                                      NAME: launcher, mcp, crawl, tools, serve
Needs work/apksim.jar and a JDK for serve. On x86_64 the runner goes through QEMU's binfmt handler.
"""
import base64
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
spec = importlib.util.spec_from_file_location("full", os.path.join(ROOT, "scripts", "ios-full-e2e-check.py"))
full = importlib.util.module_from_spec(spec)
spec.loader.exec_module(full)
check = full.check
if len(sys.argv) < 2 or not os.access(sys.argv[1], os.X_OK):
    sys.exit(__doc__)
full.MOCK_RUNNER = os.path.abspath(sys.argv[1])
FIXTURES = os.path.join(ROOT, "experimental", "ios-linux-macho", "fixtures")
TASKS, COUNTER = os.path.join(FIXTURES, "MultiScreenApp.ipa"), os.path.join(FIXTURES, "DemoApp.ipa")
DATED = os.path.join(os.path.dirname(full.MOCK_RUNNER), "apps", "CheckClock.ipa")  # built beside the runner: it shows the time to the millisecond


def run(*cmd, state, timeout=60):
    r = subprocess.run([sys.executable, *map(str, cmd)], capture_output=True, text=True, env=full.base_env(state), timeout=timeout)
    return r.returncode, r.stdout + r.stderr


def launcher(tmp):
    print("\n=== ./apksim APP.ipa, ctl.py, drive.py ===", flush=True)
    state = os.path.join(tmp, "launcher")
    proc, port, _ = full.start_mock_via_launcher(state, TASKS, ["--appearance", "dark"])
    try:
        rc, out = run(full.CTL, "list", state=state)
        check(rc == 0 and str(port) in out and "[ios:linux]" in out, f"ctl.py list ({out.strip()[-200:]})")
        rc, out = run(full.CTL, "@dev.apksim.MultiScreenApp", "tap-text", "Open Settings", state=state)
        check(rc == 0 and "tapped" in out, f"ctl.py @bundleId ({out.strip()[-200:]})")
        shot = os.path.join(tmp, "shot.png")
        rc, out = run(full.DRIVE, port, "settle", "activity", "shot " + shot, "back", "settle", "activity",
                      "fontscale 1.3", "restart", "nodes", "text-size", "fontscale 0", "device tablet", "settle",
                      "shot " + shot + ".large", f"diff {shot} {shot}.large", f"diff {shot} {shot} {shot}.bad 256",
                      f"diff {shot} {shot}.absent", "quit", state=state)
        seen = re.findall(r"^activity -> (\w+)", out, re.M)
        check(rc == 0 and seen == ["SettingsViewController", "TasksViewController"] and "restart -> ok" in out and "Tasks: 2" in out,
              f"drive.py ({out[-300:]})")
        check(os.path.isfile(shot) and open(shot, "rb").read(8) == b"\x89PNG\r\n\x1a\n", "a screenshot")
        check("text-size -> extra-extra-extra-large" in out and "fontscale 0 -> error" in out, "font scale persists across restart")
        check(re.search(r" -> size (\d+x\d+) (\d+x\d+) pixels=", out), "tablet has different dimensions")
        check("bad 256 -> error" in out and "absent -> error" in out, "invalid tolerance and unreadable image are rejected")
        check(proc.wait(15) == 0, "quit ends the launcher with 0")
    finally:
        full.stop_proc(proc)


def crawl(tmp):
    print("\n=== crawl.py ===", flush=True)
    out = os.path.join(tmp, "crawl")
    rc, text = run(full.CRAWL, TASKS, "--out", out, "--max-screens", 8, "--max-seconds", 60, "-j", 1, state=os.path.join(tmp, "crawl-state"), timeout=150)
    check(rc == 0, f"crawl.py ends with 0 ({text[-300:]})")
    found = json.load(open(os.path.join(out, "crawl.json"))) if os.path.isfile(os.path.join(out, "crawl.json")) else {}
    names = {s["activity"] for s in found.get("screens", [])}
    check({"TasksViewController", "SettingsViewController"} <= names, f"it finds both screens ({sorted(names)})")
    check(not found.get("findings") and len(found.get("edges", [])) >= 2, f"no findings ({found.get('findings')})")


def mcp(tmp):
    print("\n=== mcp.py ===", flush=True)
    apps = os.path.join(tmp, "mcp-apps")
    os.makedirs(apps)
    shutil.copy(COUNTER, apps)
    proc = subprocess.Popen([sys.executable, full.MCP, "--apps", apps, "--out", os.path.join(tmp, "mcp-out"), "--apksim", full.LAUNCHER],
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                            env=full.base_env(os.path.join(tmp, "mcp-state")))
    ids = iter(range(1, 99))

    def rpc(method, **params):
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": next(ids), "method": method, "params": params}) + "\n")
        proc.stdin.flush()
        return json.loads(proc.stdout.readline()).get("result", {})

    def tool(name, **arguments):
        r = rpc("tools/call", name=name, arguments=arguments)
        return not r.get("isError"), "".join(c.get("text", "") for c in r.get("content", [])), r.get("content", [])

    try:
        rpc("initialize", protocolVersion="2025-11-25", capabilities={}, clientInfo={"name": "check", "version": "1"})
        ok, text, _ = tool("launch", apk=os.path.join(apps, "DemoApp.ipa"))
        check(ok and "Count: 0" in text, f"launch ({text[:200]})")
        ok, text, _ = tool("tap", text="Increment")
        check(ok and "Count: 1" in text, f"tap ({text[:200]})")
        ok, text, content = tool("screenshot", max_size=320)
        images = [c for c in content if c.get("type") == "image"]
        check(ok and images and base64.b64decode(images[0]["data"])[:4] == b"\x89PNG", "screenshot")
        ok, text, _ = tool("nodes")
        check(ok and text.count('"Increment"') == 1, f"a button and its label are one node ({text[:300]})")
        ok, text, _ = tool("device", setting="appearance", value="dark")
        check(ok, f"device ({text[:200]})")
        ok, text, _ = tool("quit")
        check(ok, f"quit ({text[:200]})")
    finally:
        proc.stdin.close()
        full.stop_proc(proc)


def tools(tmp):
    print("\n=== bench.py, fleet.py and snapshot.py ===", flush=True)
    state = os.path.join(tmp, "tools-state")
    scripts = os.path.join(ROOT, "scripts")
    rc, text = run(os.path.join(scripts, "bench.py"), 1, COUNTER, "--mem", state=state)
    check(rc == 0 and "(1/1 ok)" in text and "footprint median" in text and "warm" not in text, f"benchmark ({text[-300:]})")
    rc, text = run(os.path.join(scripts, "fleet.py"), 2, COUNTER, "--log", os.path.join(tmp, "fleet"), "--",
                   "until 15000 Count: 0", "tap-text Increment", "until 5000 Count: 1", state=state)
    check(rc == 0 and "Traceback" not in text, f"two independent counters ({text[-300:]})")
    path, out = os.path.join(tmp, "spec.json"), os.path.join(tmp, "snap")
    spec = {"ipa": COUNTER, "goldens": "goldens", "matrix": {"fontscale": [1, 1.3]}, "screens": [{"name": "home"}]}
    def capture(*extra):
        with open(path, "w") as f:
            json.dump(spec, f)
        return run(os.path.join(scripts, "snapshot.py"), path, "-j", 2, "--out", out, *extra, state=state, timeout=120)
    rc, text = capture("--update")
    check(rc == 0 and "2 new" in text, f"write goldens ({text[-350:]})")
    rc, text = capture()
    check(rc == 0 and "2 match" in text, f"unchanged screen ({text[-350:]})")
    spec["screens"][0]["steps"] = ["tap-text Increment"]
    rc, text = capture()
    check(rc == 1 and "2 mismatch" in text and os.path.isfile(os.path.join(out, "diff", "home", "phone-light-en-US-1.png")),
          f"changed pixels and difference map ({text[-350:]})")
    spec["tolerance"] = {"delta": 255}
    rc, text = capture()
    check(rc == 0 and "within tolerance" in text, f"per-channel tolerance ({text[-350:]})")
    spec.update(ipa=DATED, clock="2026-03-14T09:26:53Z", timezone="America/New_York", screens=[{"name": "date"}])
    del spec["tolerance"], spec["matrix"]
    rc, text = capture("--update")
    check(rc == 0 and "1 new" in text, f"a screen with the time, at the spec's clock ({text[-350:]})")
    rc, text = capture()
    check(rc == 0 and "1 match" in text, f"the same time in the next run ({text[-350:]})")
    spec["clock"] = "2026-03-14T09:26:54Z"
    rc, text = capture()
    check(rc == 1 and "1 mismatch" in text, f"a second later is another picture ({text[-350:]})")


def serve(tmp):
    print("\n=== apksim serve ===", flush=True)
    state, apps = os.path.join(tmp, "serve"), os.path.join(tmp, "serve-apps")
    os.makedirs(state)
    os.makedirs(apps)
    # What the app keeps when its owner runs it, without `serve`.
    kept = os.path.join(state, "ios-linux", "data", "dev.apksim.MultiScreenApp", "Documents", "kept.txt")
    os.makedirs(os.path.dirname(kept))
    with open(kept, "w") as f:
        f.write("kept")
    for ipa in (TASKS, COUNTER):
        shutil.copy(ipa, apps)
    port, logs = full.free_port(), []
    proc = subprocess.Popen([full.LAUNCHER, "serve", "--port", str(port), "--apps", apps, "--warm-standby", "0"], stdout=subprocess.DEVNULL,
                            stderr=subprocess.PIPE, text=True, env=full.base_env(state))
    full.drain_lines(proc.stderr, logs)
    ws = None
    try:
        check(full.wait_http_ok(port, "/api/health", timeout=60, proc=proc), f"serve is up ({logs[-1:]})")
        listed = json.loads(full.http_req(port, "GET", "/api/apps")[2])
        listed = listed.get("apps", listed) if isinstance(listed, dict) else listed
        app = next((a for a in listed if "MultiScreen" in json.dumps(a)), {})
        check(app.get("platform") == "ios" and app.get("serverSupported") is not False, "the app can run on this server" + ("" if app.get("serverSupported") else f" ({app})"))
        ws = full.WsClient(port, f"/ws?app={app.get('id')}&codec=jpeg", timeout=60)
        ws.pump(60, until=lambda: ws.info and ws.frames and ws.stats.get("pid"))
        check(bool(ws.frames) and ws.stats.get("pid"), f"a session with frames ({logs[-1:]})")
        control = full.find_runner_port(state, pid=ws.stats.get("pid"))
        slot = re.search(r"\bdata=(\S+)", full.send_ctl(control, "stats"))
        slot = slot.group(1) if slot else ""
        check("/cache/data/dev.apksim.MultiScreenApp/serve" in slot and os.path.isdir(slot), f"the session has a data slot of its own ({slot})")
        before = len(ws.frames)
        ws.send_text("tap-text Open Settings")
        ws.pump(20, until=lambda: any("r tap-text" in t for t in ws.texts) and len(ws.frames) > before)
        check(len(ws.frames) > before, "a tap brings new frames")
        full.send_ctl(control, "settle", 60)
        check("SettingsViewController" in full.send_ctl(control, "activity"), "and the next screen")
        check(full.send_ctl(control, "restart", 60).strip() == "ok", "restart under a running session")
        before = len(ws.frames)
        ws.pump(20, until=lambda: len(ws.frames) > before)
        ws.send_text("tap-text Open Settings")
        until = time.time() + 20
        while time.time() < until and "SettingsViewController" not in full.send_ctl(control, "activity"):
            ws.pump(0.3)
        check(len(ws.frames) > before and "SettingsViewController" in full.send_ctl(control, "activity"), "the browser's session goes on after it")
        ws.close()
        ws = None
        until = time.time() + 30
        while time.time() < until and set(os.listdir(slot)) - {".lock"}:
            time.sleep(0.2)
        check(not set(os.listdir(slot)) - {".lock"}, f"the slot is emptied after the session ({os.listdir(slot)})")
        check(os.path.isfile(kept), "the app's data of launches without serve is still there")
    finally:
        if ws:
            ws.close()
        full.stop_proc(proc, 15)


PARTS = {"launcher": launcher, "mcp": mcp, "crawl": crawl, "tools": tools, "serve": serve}
with tempfile.TemporaryDirectory(prefix="apksim-ios-linux-") as tmp:
    for name in sys.argv[2:] or PARTS:
        try:
            PARTS[name](tmp)
        except Exception as e:  # the other parts still run
            check(False, f"{name}: {type(e).__name__}: {e}")
print(f"ios-linux-e2e-check: {len(full.FAILS)} failed" if full.FAILS else "ios-linux-e2e-check: ok")
sys.exit(bool(full.FAILS))
