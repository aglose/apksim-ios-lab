#!/usr/bin/env python3
"""Checks run.py, driver.py and report.py without an app and without a runner: testdata/runner.py stands in for it. Also that every app in apps/ is
described as README.md says, has a flow with its tasks, and that docs/ios-real-apps.md is what results.json makes of it. Takes seconds."""
import ast
import concurrent.futures
import json
import os
import pathlib
import plistlib
import subprocess
import sys
import tempfile
import zipfile

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import common  # noqa: E402
import driver  # noqa: E402

FIXTURES = HERE / "testdata/apps"
COMMIT = json.loads((FIXTURES / "Groceries/app.json").read_text())["commit"]


def check(ok, what):
    if not ok:
        raise SystemExit(f"FAIL: {what}")
    print(f"ok: {what}")


def builds(folder, commit=COMMIT, ok=True):
    folder.mkdir()
    with zipfile.ZipFile(folder / "Groceries-iphonesimulator.app.zip", "w") as z:
        z.writestr("Groceries.app/Info.plist", plistlib.dumps({"CFBundleExecutable": "Groceries"}))
    made = {"ok": True, "file": "Groceries-iphonesimulator.app.zip", "bytes": 1, "seconds": 1} if ok else {"ok": False, "why": "error: no such module 'Nope'"}
    common.write_json(folder / "Groceries.build.json", {"app": "Groceries", "commit": commit, "xcode": "26.3", "configuration": "Release", "date": "2027-01-01",
                                                        "builds": {"iphonesimulator": made, "iphoneos": {"ok": False, "why": "it needs a team"}}, "seconds": 1})


def run(tmp, mode, name=None, apps=FIXTURES, **build):
    here = tmp / (name or mode or "good")
    here.mkdir()
    builds(here / "builds", **build)
    env = {**os.environ, "APKSIM_REALAPPS": str(apps), "FAKE": mode, "FAKE_STATE": str(here / "mark"), "REALAPPS_LAB_COMMIT": "f" * 40, "REALAPPS_IMAGE": "e" * 40,
           "PYTHONDONTWRITEBYTECODE": "1", "REALAPPS_LIMIT": "2" if mode == "hangs" else ""}
    r = subprocess.run([sys.executable, HERE / "run.py", "--runner", "linux", "--builds", here / "builds", "--out", here / "out", "--command",
                        f"{sys.executable} {HERE / 'testdata/runner.py'}"], env=env, capture_output=True, text=True, timeout=120)
    return r.returncode, json.loads((here / "out/Groceries.json").read_text()), here / "out"


def statuses(r):
    return [t["status"] for t in r["tasks"].values()]


def runs(tmp):
    bad = tmp / "apps/Groceries"
    bad.mkdir(parents=True)
    (bad / "app.json").write_text((FIXTURES / "Groceries/app.json").read_text())
    (bad / "flow.py").write_text('def flow(app):\n    with app.task("add"):\n        app.tap("New item")\n')
    with concurrent.futures.ThreadPoolExecutor() as pool:
        jobs = {m: pool.submit(run, tmp, m) for m in ("", "forgets", "crashes", "once", "hangs", "never")}
        jobs["stale"] = pool.submit(run, tmp, "", "stale", commit="1" * 40)
        jobs["unbuilt"] = pool.submit(run, tmp, "", "unbuilt", ok=False)
        jobs["flow"] = pool.submit(run, tmp, "", "flow", bad.parent)
        got = {m: j.result() for m, j in jobs.items()}
    code, r, out = got[""]
    check(code == 0 and r["status"] == "ran" and statuses(r) == ["pass"] * 3 and r["attempts"] == 1, "a flow that works passes, in one attempt")
    check(r["first_frame_ms"] == 12 and r["gaps"] == ["AVPlayer.play", "CLGeocoder"] and (out / r["tasks"]["add"]["shot"]).exists(),
          "the first frame, the gaps and the pictures are there")
    code, r, _ = got["forgets"]
    check(code == 0 and statuses(r) == ["pass", "fail", "not reached"] and r["attempts"] == 2 and "'Milk' did not appear" in r["tasks"]["keep"]["reason"],
          "data lost over a relaunch are a failed task, and the next one is not reached")
    _, r, _ = got["crashes"]
    check(statuses(r) == ["pass", "fail", "not reached"] and "134" in r["tasks"]["keep"]["reason"] and "unrecognized selector" in r["tasks"]["keep"]["reason"],
          "a crash is a failed task with the app's last words")
    _, r, _ = got["once"]
    check(statuses(r) == ["pass"] * 3 and r["attempts"] == r["counted"] == 2 and statuses(r["others"][0])[1] == "fail", "what passes the second time only says so")
    _, r, _ = got["hangs"]
    check(statuses(r) == ["pass", "fail", "not reached"] and "no answer" in r["tasks"]["keep"]["reason"], "an app that hangs ends at the limit")
    code, r, _ = got["never"]
    check(code == 0 and r["status"] == "did not start" and "no such framework" in r["reason"] and statuses(r) == ["not reached"] * 3, "an app that does not start")
    check(got["stale"][1]["status"] == got["unbuilt"][1]["status"] == "no build" and "Nope" in got["unbuilt"][1]["reason"],
          "no build, and a build of another commit")
    code, r, _ = got["flow"]
    check(code == 1 and r["status"] == "faulty flow" and "does not end in an assertion" in r["reason"], "a task without an assertion is a faulty flow")


def reports(tmp):
    def result(runner, tasks, platform="iphonesimulator", **more):
        r = {"schema": 1, "app": "Groceries", "commit": COMMIT, "runner": runner, "platform": platform, "lab_commit": "f" * 40, "date": "2027-01-01T00:00Z",
             "status": "ran", "reason": "", "attempts": 1, "counted": 1, "gaps": [], "first_frame_ms": 50, "peak_memory_mb": 80, "about": {}, **more}
        r["tasks"] = {i: {"status": s, "reason": "'a|b' did not appear" if s == "fail" else "", "screen": ["<Milk>"], "shot": None, "seconds": 1}
                      for i, s in zip(("add", "keep", "remove"), tasks)}
        return r

    def page(name, *results, options=()):
        folder = tmp / name
        folder.mkdir()
        for i, r in enumerate(results):
            common.write_json(folder / f"{i}/Groceries.json", r)
        p = subprocess.run([sys.executable, HERE / "report.py", "--file", folder / "results.out", "--page", folder / "page.md", "--results", folder],
                           env={**os.environ, "APKSIM_REALAPPS": str(FIXTURES), "PYTHONDONTWRITEBYTECODE": "1"}, capture_output=True, text=True)
        return (folder / "page.md").read_text() if p.returncode == 0 else p.stderr

    good, lost, none = ("pass",) * 3, ("pass", "fail", "not reached"), ("not reached",) * 3
    text = page("lost", result("coresim", good), result("linux", lost, gaps=["CLGeocoder"]))
    check("**1 of 3 tasks" in text and "| Work on Apple's simulator and not on Linux | 2 |" in text, "a failed task and one that it kept from running count against Linux")
    check("'a\\|b'" in text and "&lt;Milk>" in text and "- CLGeocoder: Groceries" in text, "the reason, the screen and the gaps are on the page")
    text = page("faulty", result("coresim", lost), result("linux", good))
    check("**1 of 1 tasks" in text and "counts neither way | 2 |" in text and text.count("*(not counted)*") == 2 and "milk is there" in text.lower(),
          "what fails on Apple's simulator stays in the table and counts neither way")
    text = page("alone", result("linux", good))
    check("no task yet" in text and "did not start there), so not counted | 3 |" in text, "without Apple's simulator nothing counts")
    text = page("asleep", result("coresim", none, status="did not start", reason="no answer"), result("linux", good))
    check("no task yet" in text and "counts neither way | 0 |" in text, "an app that Apple's simulator did not start is no faulty flow")
    text = page("dead", result("coresim", good), result("linux", none, status="did not start", reason="fatal"))
    check("**0 of 3 tasks" in text, "an app that does not start on Linux has failed all its tasks")
    text = page("second", result("coresim", good), result("linux", good, attempts=2, counted=2), result("linux", lost, "iphoneos"))
    check(text.count("yes (2nd try)") == 3 and "1 of 3 such tasks" in text, "second tries are marked, and the build for the device counts apart")
    check("0 of" not in page("old", result("coresim", good), result("linux", none, commit="2" * 40)), "results of another commit of the app are not used")
    check("a second result" in page("twice", result("linux", lost), result("linux", good)), "two results of one app on one runner are refused")


def nodes():
    got = driver.parse_nodes(r'text="a; \"b\"" id="x" role="Button" [1,2,3,4] clickable ; desc="Tip (20 %)" role="Switch" [5,6,7,8] ')
    check(len(got) == 2 and got[0].text == 'a; "b"' and "clickable" in got[0].flags and driver.matches(got[1], "Tip"), "nodes are read, quotes and semicolons too")


def row():
    """The Linux runner names the row of a picker, and the button in it has no name of its own."""
    sent = []

    class Row:
        def send(self, line, seconds):
            sent.append(line)
            return {"display": "786x1704 density 2", "nodes": 'desc="Currency" role="Row" [72,776,714,817] ; text="Currency" role="StaticText" [72,776,217,817] ; '
                    'role="Button" [611,776,714,817] clickable '}.get(line, "ok")
    driver.App(Row(), ["a"], ".").tap("Currency")
    check("tap 662 796" in sent, "a touch on a row that is named for its control goes to the control")


def lost_swipe():
    """A swipe that begins on a control which takes it (a segmented one, 560 to 610 here) moves nothing. The list has two swipes in it."""
    sent, moved = [], [0]

    class Taken:
        def send(self, line, seconds):
            if line.startswith("drag"):
                sent.append(int(line.split()[2]))
                if sent[-1] < 530 and moved[0] < 2:
                    moved[0] += 1
            y = 700 - 200 * moved[0]
            return {"display": "400x800 density 1", "nodes": f'text="Save" role="Button" [0,{y},400,{y + 40}] clickable '}.get(line, "ok")
    app = driver.App(Taken(), ["a"], ".")
    try:
        app.scroll_to("Gone")
        check(False, "a text that is nowhere is not found")
    except driver.Failure:
        check(moved[0] == 2 and len(set(sent)) == 2, "after a swipe that a control took, the next begins elsewhere")


def letterbox():
    """An app without a launch screen: its window is 320x480 points, and iOS shows it larger and in the middle."""
    sent = []

    class Small:
        def send(self, line, seconds):
            sent.append(line)
            return {"display": "1206x2622 density 3", "nodes": 'role="UIWindow" [0,0,960,1440] ; text="Go" role="Button" [100,100,300,200] clickable '}.get(line, "ok")
    driver.App(Small(), ["a"], ".").tap("Go")
    check("tap 251 595" in sent, f"a touch goes where iOS shows a small window ({[s for s in sent if s.startswith('tap')]})")


def apps():
    found = common.load()
    for name, app in found.items():
        tree = ast.parse((common.APPS / name / "flow.py").read_text(encoding="utf-8"))
        calls = [n.args[0].value for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "task"
                 and n.args and isinstance(n.args[0], ast.Constant)]
        if sorted(calls) != sorted(t["id"] for t in app["tasks"]):
            check(False, f"{name}: flow.py has the tasks of app.json")
    check(True, f"{len(found)} apps are described, each with a flow of the same tasks")
    plan = subprocess.run([sys.executable, HERE / "build.py", "--plan", "3"], capture_output=True, text=True).stdout
    check(sorted(" ".join(g["apps"] for g in json.loads(plan)).split()) == sorted(found), "the workflow's groups have every app once")
    r = subprocess.run([sys.executable, HERE / "report.py", "--check"], capture_output=True, text=True)
    check(r.returncode == 0, f"docs/ios-real-apps.md: {(r.stdout + r.stderr).strip()}")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="realapps-selftest-") as t:
        t = pathlib.Path(t).resolve()
        for part in (nodes, row, lost_swipe, letterbox, lambda: runs(t), lambda: reports(t), apps):
            part()
