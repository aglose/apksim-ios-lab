#!/usr/bin/env python3
"""Checks run.py, driver.py, report.py, build.py and image.py without an app and without a runner: testdata/runner.py stands in for it. Also that every app in apps/ is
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
import build  # noqa: E402
import common  # noqa: E402
import driver  # noqa: E402
import image  # noqa: E402

FIXTURES = HERE / "testdata/apps"
COMMIT = json.loads((FIXTURES / "Groceries/app.json").read_text())["commit"]


def check(ok, what):
    if not ok:
        raise SystemExit(f"FAIL: {what}")
    print(f"ok: {what}")


def builds(folder, commit=COMMIT, ok=True, whole=True):
    folder = folder / "Groceries"
    folder.mkdir(parents=True)
    with zipfile.ZipFile(folder / "Groceries-iphonesimulator.app.zip", "w") as z:
        z.writestr("Groceries.app/Info.plist" if whole else "nothing", plistlib.dumps({"CFBundleExecutable": "Groceries"}))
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
    going = tmp / "going/Groceries"
    going.mkdir(parents=True)
    (going / "app.json").write_text((FIXTURES / "Groceries/app.json").read_text())
    (going / "flow.py").write_text((FIXTURES / "Groceries/flow.py").read_text().replace('task("keep")', 'task("keep", go_on=True)').replace(
        'app.swipe("left", on="Milk")\n        app.tap("Delete")', "app.relaunch()"))
    between = tmp / "between/Groceries"
    between.mkdir(parents=True)
    (between / "app.json").write_text((FIXTURES / "Groceries/app.json").read_text())
    (between / "flow.py").write_text((FIXTURES / "Groceries/flow.py").read_text().replace('    with app.task("keep")', '    app.relaunch()\n    with app.task("keep")'))
    with concurrent.futures.ThreadPoolExecutor() as pool:
        jobs = {m: pool.submit(run, tmp, m) for m in ("", "forgets", "crashes", "once", "hangs", "never", "refuses", "dies", "dies-once")}
        jobs["stale"] = pool.submit(run, tmp, "", "stale", commit="1" * 40)
        jobs["unbuilt"] = pool.submit(run, tmp, "", "unbuilt", ok=False)
        jobs["broken"] = pool.submit(run, tmp, "", "broken", whole=False)
        jobs["went on"] = pool.submit(run, tmp, "forgets", "went-on", going.parent)
        jobs["had ended"] = pool.submit(run, tmp, "crashes", "had-ended", going.parent)
        jobs["between"] = pool.submit(run, tmp, "crashes", "between-tasks", between.parent)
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
    for mode, words in (("refuses", "image not found"), ("dies", "no delegate")):
        code, r, _ = got[mode]
        check(code == 0 and r["status"] == "did not start" and words in r["reason"] and r["attempts"] == 2 and statuses(r) == ["not reached"] * 3,
              f"an app that ends at its launch did not start, and the flow is not at fault ({mode}: {r['status']})")
    _, r, _ = got["dies-once"]
    check(r["status"] == "ran" and statuses(r) == ["pass"] * 3 and r["counted"] == 2, "a launch that failed once is tried again")
    _, r, _ = got["went on"]
    check(statuses(r) == ["pass", "fail", "pass"], "go_on goes on after a failure")
    _, r, _ = got["had ended"]
    check(statuses(r) == ["pass", "fail", "not reached"], "go_on does not go on without an app: what follows has not failed")
    code, r, _ = got["between"]
    check(code == 0 and r["status"] == "ran" and statuses(r) == ["pass", "not reached", "not reached"] and "unrecognized selector" in r["reason"] and r["attempts"] == 2,
          "an app that ends between two tasks is no faulty flow")
    code, r, out = got["broken"]
    check(code == 1 and r["status"] == "error" and r["attempts"] == 0 and r["date"], "a fault of run.py is an error, with all that a result has")
    made = subprocess.run([sys.executable, HERE / "report.py", "--file", tmp / "broken.json", "--page", tmp / "broken.md", "--results", out],
                          env={**os.environ, "APKSIM_REALAPPS": str(FIXTURES)}, capture_output=True, text=True)
    check(made.returncode == 0 and "Linux, error:" in (tmp / "broken.md").read_text() and "No result from Apple's" in (tmp / "broken.md").read_text(),
          f"an error is on the page and does not keep the others from it {made.stderr[-300:]}")
    check(got["stale"][1]["status"] == got["unbuilt"][1]["status"] == "no build" and "Nope" in got["unbuilt"][1]["reason"],
          "no build, and a build of another commit")
    code, r, _ = got["flow"]
    check(code == 1 and r["status"] == "faulty flow" and "does not end in an assertion" in r["reason"], "a task without an assertion is a faulty flow")


def reports(tmp):
    def result(runner, tasks, platform="iphonesimulator", **more):
        r = {"schema": 1, "app": "Groceries", "commit": COMMIT, "runner": runner, "platform": platform, "run": "https://example.org/runs/77", "date": "2027-01-01T00:00Z",
             "status": "ran", "reason": "", "attempts": 1, "counted": 1, "gaps": [], "first_frame_ms": 50, "peak_memory_mb": 80, "about": {}, **more}
        r["tasks"] = {i: {"status": s, "reason": "'a|b' did not appear" if s == "fail" else "", "screen": ["<Milk>"], "shot": None, "seconds": 1}
                      for i, s in zip(("add", "keep", "remove"), tasks)}
        return r

    def page(name, *results):
        folder = tmp / name
        folder.mkdir()
        for i, r in enumerate(results):
            common.write_json(folder / f"{i}/Groceries.json", r)
        # What an app's build may leave behind: a result, and the build of another app.
        common.write_json(folder / "b/Other/Groceries.json", result("linux", good))
        about = {"app": "Groceries", "commit": COMMIT, "xcode": "26.3", "configuration": "Release", "date": "", "builds": {}}
        common.write_json(folder / "b/Other/Groceries.build.json", {**about, "xcode": "6.6.6"})
        common.write_json(folder / "b/Groceries/Groceries.build.json", about)
        p = subprocess.run([sys.executable, HERE / "report.py", "--file", folder / "results.out", "--page", folder / "page.md", "--results",
                            *(folder / str(i) for i in range(len(results))), "--builds", folder / "b"],
                           env={**os.environ, "APKSIM_REALAPPS": str(FIXTURES), "PYTHONDONTWRITEBYTECODE": "1"}, capture_output=True, text=True)
        return (folder / "page.md").read_text() if p.returncode == 0 else p.stderr

    good, lost, none = ("pass",) * 3, ("pass", "fail", "not reached"), ("not reached",) * 3
    text = page("lost", result("coresim", good), result("linux", lost, gaps=["CLGeocoder"], attempts=2))
    check("**1 of 3 tasks" in text and "and fail on Linux | 1 |" in text and "in a task before | 1 |" in text and "in 1 app. 0 apps do all" in text,
          "a failed task and one that it kept from running count against Linux, each in its own line")
    check("On Linux 1 app repeated, 0 of them with the second run counted; on Apple's simulator 0 apps repeated, 0 of them" in text, "a second run is told of when it does not count")
    check("Xcode 26.3" in text and "6.6.6" not in text, "only an app's own build file is read, and no result from among the builds")
    check("[run 77](https://example.org/runs/77)" in text and "50 ms / 50 ms" in text, "the page names the run and the times")
    check("'a\\|b'" in text and "&lt;Milk>" in text and "- CLGeocoder: Groceries" in text, "the reason, the screen and the gaps are on the page")
    text = page("faulty", result("coresim", lost), result("linux", good))
    check("**1 of 1 tasks" in text and "counts neither way | 2 |" in text and text.count("*(not counted)*") == 2 and "milk is there" in text.lower(),
          "what fails on Apple's simulator stays in the table and counts neither way")
    text = page("alone", result("linux", good))
    check("no task yet" in text and "did not start there), so not counted | 3 |" in text, "without Apple's simulator nothing counts")
    text = page("asleep", result("coresim", none, status="did not start", reason="no answer"), result("linux", good))
    check("no task yet" in text and "counts neither way | 0 |" in text, "an app that Apple's simulator did not start is no faulty flow")
    text = page("dead", result("coresim", good), result("linux", none, status="did not start", reason="fatal"))
    check("**0 of 3 tasks" in text and "in a task before | 3 |" in text and "\u2013 / 50 ms" in text and "\u2013 / 80 MB" in text,
          "an app that does not start on Linux does none of its tasks, and its time and memory are not shown")
    text = page("slow", result("coresim", good, launched_twice=True, first_frame_ms=None), result("linux", good))
    check("50 ms / launched twice" in text and "in 1 app. 1 app does all of its tasks" in text, "a launch that simctl had to be asked for twice has no time")
    text = page("second", result("coresim", good), result("linux", good, attempts=2, counted=2), result("linux", lost, "iphoneos"))
    check(text.count("yes (2nd try)") == 3 and "1 of 3 such tasks" in text, "second tries are marked, and the build for the device counts apart")
    text = page("old", result("coresim", good), result("linux", none, commit="2" * 40))
    check("No result from Linux, so not counted | 3 |" in text, "results of another commit of the app are not used")
    check("a second result" in page("twice", result("linux", lost), result("linux", good)), "two results of one app on one runner are refused")


def nodes():
    got = driver.parse_nodes(r'text="a; \"b\"" id="x" role="Button" [1,2,3,4] clickable ; desc="Tip (20 %)" role="Switch" [5,6,7,8] ')
    check(len(got) == 2 and got[0].text == 'a; "b"' and "clickable" in got[0].flags and driver.matches(got[1], "Tip"), "nodes are read, quotes and semicolons too")


class Screen:
    """A runner of which the test says what is on its screen: text, or a function of the commands so far."""

    def __init__(self, nodes, size="400x800 density 1"):
        self.nodes, self.size, self.sent = nodes, size, []

    def send(self, line, seconds):
        self.sent.append(line)
        if line == "nodes":
            reply = self.nodes(self.sent) if callable(self.nodes) else self.nodes
            if reply is None:
                raise driver.Ended("the app ended")
            return reply
        return self.size if line == "display" else "ok"


def item(text, y=200, more=""):
    return f'text="{text}" role="StaticText" [0,{y},400,{y + 40}] {more}'


def assertions(tmp):
    """Each of them has to fail when it should: a flow proves nothing otherwise."""
    def fails(what, nodes, use, words="", kind=driver.Failure):
        app = driver.App(Screen(nodes), ["a", "b"], tmp, slow=0.05)
        try:
            use(app)
        except kind as e:
            return check(words in str(e), f"{what}: {e}")
        check(False, f"{what} fails")
    two = item("Milk") + "; " + item("Bread", 300)
    fails("wait_text", two, lambda a: a.wait_text("Eggs"), "did not appear")
    fails("no_text", two, lambda a: a.no_text("Milk"), "still there")
    fails("no_text of what comes back", lambda sent: two if sent.count("nodes") > 3 else item("Bread"), lambda a: a.no_text("Milk"), "came back")
    fails("no_text on an empty screen", "", lambda a: a.no_text("Milk"), "nothing at all")
    fails("no_text on a screen that cannot be read", "error: busy", lambda a: a.no_text("Milk"), "cannot be read")
    fails("has on a screen that cannot be read", "error: busy", lambda a: a.has("Milk"), "cannot be read")
    fails("above", two, lambda a: a.above("Bread", "Milk"), "not above")
    fails("expect", two, lambda a: a.expect(False, "more"), "expected more")
    fails("what is off the screen", item("Milk", 200, "offscreen ") + "; " + item("Bread", 900), lambda a: a.wait_text(("Milk", "Bread")), "did not appear")
    fails("toggle of a switch that stays as it is", 'desc="Wi-Fi (0)" role="Switch" [300,200,400,240] clickable ', lambda a: a.toggle("Wi-Fi"), "did not change")
    fails("is_on of a row without a switch", 'text="Location" role="Switch" [0,200,400,240] clickable ', lambda a: a.is_on("Location"), "no switch")
    app = driver.App(Screen(two), ["a", "b"], tmp, slow=0.05)
    app.wait_text("Milk"), app.no_text("Eggs"), app.above("Milk", "Bread"), app.expect(True, "")
    check([driver.switch_state(t) for t in ("1", "off", "Wi-Fi (on)", "A (b) (0)", "Location", "Lesson 1", "")] == [True, False, True, False, None, None, None],
          "the assertions pass when they should, and switches are read")

    def flow(nodes, go_on):
        app = driver.App(Screen(nodes), ["a", "b"], tmp, slow=0.05)
        try:
            for i in ("a", "b"):
                with app.task(i, go_on=go_on):
                    app.wait_text("Eggs" if i == "a" else "Milk")
        except driver.Failure:
            pass
        return [app._results[i]["status"] for i in app._results]
    check(flow(two, False) == ["fail"] and flow(two, True) == ["fail", "pass"] and flow(lambda sent: None, True) == ["fail"],
          "a failure ends the flow, unless it may go on and the app is there")


def images():
    def artifact(run, sha, day, **more):
        return {"name": "ios-linux-image", "created_at": f"2027-01-{day:02}", "expired": False,
                "workflow_run": {"id": run, "head_sha": sha, "repository_id": 1, "head_repository_id": 1}, **more}

    def source(commit):
        if commit == "gone":
            raise subprocess.CalledProcessError(128, "git")
        return ["new"] if commit == "other" else ["ours"]
    events = {1: "push", 2: "pull_request", 3: "push", 5: "workflow_dispatch", 7: "push"}
    fork = artifact(6, "same", 8)
    fork["workflow_run"]["head_repository_id"] = 2
    kept = [artifact(1, "same", 1), artifact(2, "same", 5), artifact(3, "other", 6), artifact(4, "gone", 7), fork, artifact(7, "same", 9, expired=True)]
    found = image.choose(kept, source, events.get)
    check(found and found["workflow_run"]["id"] == 1, "the image is the newest of our source, and not one of a pull request, of a fork or expired")
    check(image.choose([*kept, artifact(5, "same", 4)], source, events.get)["workflow_run"]["id"] == 5 and image.choose(kept[1:], source, events.get) is None,
          "a newer one is taken, and none when there is none")


def builder(tmp):
    """An app whose build fails in a way that nobody thought of, after one that left files of another app."""
    app, real = json.loads((FIXTURES / "Groceries/app.json").read_text()), build.build

    def wild(app, out):
        raise KeyError("CFBundleIdentifier")

    def messy(app, out):
        for name in ("Groceries.log", "Groceries-iphoneos.ipa", "Other.build.json", "Groceries.json"):
            (out / name).write_text("x")
        return {"app": "Groceries", "builds": {"iphoneos": {"ok": True}, "iphonesimulator": {"ok": False, "why": ""}}}
    try:
        build.build = messy
        build.one(app, tmp / "built")
        check(sorted(f.name for f in (tmp / "built").rglob("*.*")) == ["Groceries-iphoneos.ipa", "Groceries.build.json", "Groceries.log"], "only what is ours is taken from a build")
        build.build = wild
        r = build.one(app, tmp / "built")
        check(not r["builds"]["iphoneos"]["ok"] and "KeyError" in r["builds"]["iphoneos"]["why"] and not list((tmp / "built").rglob("*.ipa")),
              "a build that fails in an unknown way is a result too")
    finally:
        build.build = real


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
        for part in (nodes, lambda: assertions(t), images, lambda: builder(t), row, lost_swipe, letterbox, lambda: runs(t), lambda: reports(t), apps):
            part()
