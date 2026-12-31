#!/usr/bin/env python3
"""Checks how scripts/crawl.py makes a screen's id (canon, structure), on node trees written here (no apksim, a second).

- A detail screen per item whose only difference is a label's length (a place's region, left-aligned and as wide as its
  text) is one screen: the label's centre moving into the next third of the width does not make another.
- Layouts that differ are still told apart: a control in another third, a card more, another class.
- A label inside a row of a list is placed by its row, so rows that differ only in text still fold into one.
- SCREEN_IDS 1 makes ids as before (the label's own centre), and a seed without "screen_ids" walks with 1, one with 2
  with 2, so a seeded walk's ids match its seed's; a stopped or finished walk writes "screen_ids".
- Screen reads retry errors, fall back from optional commands and reject unreadable trees without ending a live app.

Exit status 1 on any failed expectation.
"""
import json, os, re, sys, tempfile, types
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import crawl  # noqa: E402

failures = []


def check(ok, what, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f": {detail}" if detail and not ok else ""), flush=True)
    if not ok:
        failures.append(what)


def rec(depth, cls, box, text="", flags="v", rid=""):
    return crawl.Rec(depth, cls, rid, flags, box, text, "", "")


def place(city, region, region_right, extra=(), button_x=(700, 800)):
    """A place's page, 822 wide: a close button, the title block (name and region, left-aligned), a card, tabs."""
    return [rec(0, "FrameLayout", (0, 0, 822, 1600)),
            rec(1, "Button", (20, 60, 100, 140), flags="vc", rid="close"),
            rec(1, "View", (116, 60, 618, 161), flags="v", rid="weather_place_title"),
            rec(2, "TextView", (132, 68, 132 + 12 * len(city), 121), city),
            rec(2, "TextView", (132, 121, region_right, 153), region),
            rec(1, "View", (20, 300, 802, 600), rid="card"),
            rec(2, "TextView", (40, 320, 400, 360), "Light rain")] + list(extra) + [
            rec(1, "Button", (button_x[0], 1450, button_x[1], 1550), "Ski", flags="vc")]


def sid(recs):
    return crawl.structure("dev.example.MainActivity", recs)[0]


def check_reads():
    tree = "0\tTextField\t\tvp\t0,0,80,30"
    combined = "MainController\x1d" + tree
    target = crawl.structure("MainController", crawl.parse_tree(tree))[0]
    silent = "error: the app did not answer in time: its main thread is busy or stopped"
    queued = "error: busy: an earlier control command is still running"
    exception = "error: java.util.ConcurrentModificationException"
    crash = "error: app crashed: java.lang.IllegalStateException"

    class Reader(crawl.Instance):
        """Script replies per command. A list runs out, a single reply repeats."""

        def __init__(self, replies):
            self.ctx = {"skip_re": re.compile(crawl.DEFAULT_SKIP), "stable_ms": 0}
            self.replies = replies
            self.calls, self.waits, self.ends = [], [], []

        def say(self, cmd):
            if cmd.startswith("wait-tree "):
                self.waits.append(int(cmd.split()[1]))
                cmd = "wait-tree"
            self.calls.append(cmd)
            reply = self.replies[cmd]
            return reply.pop(0) if isinstance(reply, list) else reply

        def ended(self, cmd):
            self.ends.append(cmd)
            return {"kind": "crash", "detail": "app crashed"}

        def read(self, cmd):
            if cmd in ("activity", "nodes tree"):
                self._has_ui_tree = False
            self.ctx["explore_fast"] = cmd == "ui-tree fast"
            if cmd == "nodes tree all":
                return self.password_shown()
            if cmd == "wait-tree":
                return self.wait_waypoint(target)["id"]
            return crawl.structure(*self.read_ui())[0]

    def rejects(app, read, calls, detail):
        try:
            read()
        except crawl.ReplayFailed as exc:
            check(app.calls == calls and not app.ends and detail in str(exc),
                  f"{calls} reports {detail} without ending the app", f"{exc}, {app.calls}, {app.ends}")
        else:
            check(False, f"{calls} accepted {detail}")

    basic = {"activity": "MainController", "nodes tree": tree}
    for cmd, good in {**basic, "nodes tree all": tree, "ui-tree": combined, "ui-tree fast": combined, "wait-tree": combined}.items():
        before = ["activity"] if cmd == "nodes tree" else []
        after = ["nodes tree"] if cmd == "activity" else []
        for error in (silent, queued, exception):
            app = Reader({**basic, cmd: [error, error, good]})
            got = app.read(cmd)
            check(got == (True if cmd == "nodes tree all" else target) and app.calls == before + [cmd] * 3 + after and not app.ends,
                  f"{cmd} succeeds on its third attempt after {error}", str(app.calls))
            app = Reader({**basic, cmd: error})
            if error == exception and cmd.startswith(("ui-tree", "wait-tree")):
                if cmd == "wait-tree":
                    app.replies["ui-tree"] = combined
                fallback = ["ui-tree"] if cmd == "wait-tree" else ["activity", "nodes tree"]
                check(app.read(cmd) == target and app.calls == [cmd] * 3 + fallback and not app.ends,
                      f"{cmd} falls back after three command errors", str(app.calls))
                app.replies[cmd] = good
                check(app.read(cmd) == target and app.calls[-1] == cmd, f"{cmd} is still available next time")
            else:
                rejects(app, lambda: app.read(cmd), before + [cmd] * 3, error)

        app = Reader({**basic, cmd: crash})
        try:
            app.read(cmd)
        except crawl.Gone as exc:
            check(app.calls == before + [cmd] and len(app.ends) == 1 and exc.crash["kind"] == "crash",
                  f"{cmd} immediately reports an explicit app crash", str(app.calls))
        else:
            check(False, f"{cmd} missed an explicit app crash")

    for bad in ("", "not a tree", tree + "\x1e1\tButton\t\tvc\tbad"):
        app = Reader({"ui-tree": "MainController\x1d" + bad, **basic})
        check(crawl.structure(*app.read_ui())[0] == target and app.calls == ["ui-tree", "activity", "nodes tree"],
              "an empty or malformed combined tree falls back to separate reads", str(app.calls))
        app = Reader({"ui-tree": "unknown command: ui-tree", "activity": "MainController", "nodes tree": bad})
        rejects(app, app.observe, ["ui-tree", "activity", "nodes tree"], "empty or invalid")
        app = Reader({"nodes tree all": bad})
        rejects(app, app.password_shown, ["nodes tree all"], "empty or invalid")

    app = Reader({"wait-tree": exception, "ui-tree": exception, "activity": "MainController", "nodes tree": exception})
    rejects(app, lambda: app.wait_waypoint(target), ["wait-tree"] * 3 + ["ui-tree"] * 3 + ["activity"] + ["nodes tree"] * 3, exception)
    app = Reader({"ui-tree": "\x1d" + tree, "activity": ""})
    rejects(app, app.observe, ["ui-tree", "activity"], "invalid activity")
    app = Reader({"nodes tree": exception})
    rejects(app, lambda: app.tap_checked("tap 3 4"), ["nodes tree"] * 3, exception)
    app = Reader({"nodes tree": [exception, "0\tButton\t\tvc\t0,0,80,30"], "tap 3 4": "ok"})
    app.tap_checked("tap 3 4")
    check(app.calls == ["nodes tree", "nodes tree", "tap 3 4"], "only the read is repeated before a checked tap")

    app = Reader({"wait-tree": ["Other\x1d" + tree, "MainController\x1dgarbage"], "ui-tree": combined})
    check(app.wait_waypoint(target, exact=True)["id"] == target and app.calls == ["wait-tree", "wait-tree", "ui-tree"],
          "a malformed wait after a valid one polls instead of returning a stale screen", str(app.calls))
    app = Reader({"wait-tree": exception, "ui-tree": combined})
    with patch.object(crawl, "time") as clock:
        clock.monotonic.side_effect = [0, 0, 0.25, 0.5, 0.5]
        got = app.wait_waypoint(target, timeout=0.5)
        check(got["id"] == target and app.waits == [500, 250] and not clock.sleep.called,
              "wait-tree retries and polling share the original deadline", str(app.waits))

    app = Reader({"ui-tree": "unknown command: ui-tree", "activity": "unknown command: activity", "nodes tree": tree})
    check(app.read_ui()[0] == app.read_ui()[0] == "app" and app.calls.count("ui-tree") == 1,
          "older runners use the app name and skip unsupported combined reads")
    app = Reader({"ui-tree": "none", "wait-tree": "none"})
    check(app.observe()["id"] == app.wait_waypoint(target)["id"] == "EXIT", "none still means the app exited")

    # Exercise the worker paths where reads can fail after the replay itself has already failed or succeeded.
    with tempfile.TemporaryDirectory(prefix="crawl-read-check-") as out:
        args = crawl.parse(["sample.apk", "--out", out, "--stable-ms", "0"])
        ex = crawl.Explorer("new", "sample.apk", args, out, [])
        app = Reader({"ui-tree": "unknown command: ui-tree", "activity": exception})
        app.quit = lambda **kw: None
        ex.instances = [app]
        screen = {"id": target, "path": {"start": None, "steps": []}, "depth": 0}
        try:
            def failed_step(*args, **kw):
                raise crawl.ReplayFailed("step failed")
            app.reach = failed_step
            ex.explore_seeded({"screens": [screen], "edges": []}, [target])
            check([f["kind"] for f in ex.findings] == ["replay"] and target in ex.unexplored()
                  and app.calls == ["ui-tree"] + ["activity"] * 3 and not app.ends,
                  "an unreadable seeded screen is a replay failure and stays unexplored", str(ex.findings))
            app.parked = (target, {"id": target, "activity": "MainController", "recs": crawl.parse_tree(tree)}, None)
            result = ex.explore_level([screen])[0]
            check(exception in result["unstable"] and not app.ends, "an unreadable stability check marks the screen unstable")

            # A waypoint read fails twice. A third read would see the intermediate page, with steps still to go.
            app.replies = {"activity": [exception] * 6 + ["Middle"] * 2, "nodes tree": tree}
            app.from_launch_data = lambda: False
            app.parked = None
            app.reach = lambda *a, **kw: app.read_ui()
            route = dict(screen, path={"start": None, "steps": ["tap-text Middle", "tap-text Destination"]})
            result = ex.observe_at(app, route)
            check(exception in result.get("failed", "") and app.parked is None and len(app.replies["activity"]) == 2,
                  "an unreadable waypoint cannot replace the destination with an intermediate screen", str(result))
            app.replies["activity"] = "Middle"
            app.reach = failed_step
            result = ex.observe_at(app, route)
            check(result.get("note") == "step failed" and result["obs"]["activity"] == "Middle",
                  "a failed navigation step still reports the page it reached", str(result))

            # A stale screen has a coordinate tap. A failed stability read must stop work before any input.
            button = "0\tButton\t\tvc\t0,0,80,30\t" + "a" * 42
            recs = crawl.parse_tree(button)
            page = crawl.structure("MainController", recs)[0]
            inputs = []
            def record(cmd):
                inputs.append(cmd)
                if cmd.startswith("tap"):
                    raise crawl.ReplayFailed("stale tap")
            app.expect_ok = record
            app.settle = lambda *a: True
            app.replies = {"activity": exception}
            app.parked = (page, {"id": page, "activity": "MainController", "recs": recs}, None)
            result = ex.explore_level([dict(screen, id=page)])[0]
            check(not inputs and result["truncated"] and result["unstable"],
                  "no control is tapped after a failed stability read", str(inputs))

            # The form can change after typing. A failed read must not scroll using its old layout.
            inputs.clear()
            app.expect_ok = inputs.append
            ex.args.no_stability_check = True
            ex.args.fill = "sample"
            recs = crawl.parse_tree("0\tScrollView\t\tvs\t0,0,300,700\x1e1\tField\t\tve\t0,0,80,30")
            page = crawl.structure("MainController", recs)[0]
            app.parked = (page, {"id": page, "activity": "MainController", "recs": recs}, None)
            result = ex.explore_level([dict(screen, id=page)])[0]
            check(inputs == ["tap 40 15", "type sample"] and result["truncated"],
                  "an unreadable form is not scrolled at stale coordinates", str(inputs))
            ex.args.fill = None

            inputs.clear()
            # A read failure after a successful drag does not prove that a destination below the fold vanished.
            recs = crawl.parse_tree("0\tScrollView\t\tvs\t0,0,300,700")
            page = crawl.structure("MainController", recs)[0]
            parent = dict(screen, id=page, activity="MainController", origin="walked")
            ex.screens = {page: parent, "child": {"id": "child", "origin": "carried", "parent": page}}
            ex.order = [page, "child"]
            app.parked = (page, {"id": page, "activity": "MainController", "recs": recs}, None)
            ex.walk([parent])
            seed = {"edges": [{"from": page, "to": "child", "action": "below"}]}
            check(inputs == [crawl.scroll_cmd(recs)] and page in ex.partial and page in ex.unexplored()
                  and crawl.lost_carried(ex, seed) == {"child": "unknown"} and not crawl.compare_edges(ex, seed)["removed"],
                  "an interrupted scroll leaves the source partial and its missing transition unknown", str(inputs))

            # Refusing the drag leaves the controls already seen, including their skip decisions.
            recs = crawl.parse_tree("0\tScrollView\t\tvs\t0,0,300,700\x1e1\tButton\t\tvc\t0,0,80,30\tDelete")
            page = crawl.structure("MainController", recs)[0]
            app.parked = (page, {"id": page, "activity": "MainController", "recs": recs}, None)
            app.expect_ok = failed_step
            result = ex.explore_level([dict(screen, id=page)])[0]
            check(result["truncated"] and result["actions"] and result["actions"][0]["skipped"],
                  "a refused drag keeps known controls and marks the screen partial")
        finally:
            ex.close()


def main():
    crawl.SCREEN_IDS = 2
    miami = place("Miami", "Florida, United States", 389)
    boston = place("Boston", "Massachusetts, United States", 483)
    check(sid(miami) == sid(boston), "Boston and Miami, whose regions differ in length, are one screen", f"{sid(miami)} {sid(boston)}")
    alert = [rec(1, "View", (20, 620, 802, 700), rid="alert"), rec(2, "TextView", (40, 630, 300, 690), "Flood watch")]
    check(sid(place("Miami", "Florida, United States", 389, alert)) != sid(miami), "a card more is another screen")
    check(sid(place("Miami", "Florida, United States", 389, button_x=(20, 120))) != sid(miami),
          "a control in another third is another screen")
    other = [r if r.rid != "card" else rec(1, "ScrollView", r.box, flags="vs", rid="card") for r in miami]
    check(sid(other) != sid(miami), "another class is another screen")

    def lst(names):
        recs = [rec(0, "FrameLayout", (0, 0, 822, 1600)), rec(1, "RecyclerView", (0, 0, 822, 1600), flags="vs")]
        for k, n in enumerate(names):
            top = 100 + 120 * k
            recs += [rec(2, "LinearLayout", (0, top, 822, top + 110), flags="vc"), rec(3, "TextView", (20, top, 20 + 25 * len(n), top + 50), n)]
        return recs
    check(sid(lst(["Paris", "San Francisco", "Rio"])) == sid(lst(["Oslo", "Lima", "Ho Chi Minh City"])),
          "a list whose rows' labels differ in length is one screen")

    crawl.SCREEN_IDS = 1
    check(sid(miami) != sid(boston), "SCREEN_IDS 1 still places a label by its own centre (ids as walks before it made)")

    # load_seed: the seed's way of making ids
    for seed_doc, want in (({}, 1), ({"screen_ids": 2}, 2), ({"screen_ids": 1}, 1)):
        d = tempfile.mkdtemp(prefix="crawl-ids-check-")
        doc = {"screens": [{"id": "MainActivity-00000000"}], "combos": [], "screen_titles": False, **seed_doc}
        with open(os.path.join(d, "crawl.json"), "w") as f:
            json.dump(doc, f)
        crawl.SCREEN_IDS = 2
        args = types.SimpleNamespace(seed=d, only_ids=["MainActivity-00000000"], screen_titles=False)
        crawl.load_seed(args, d, [])
        check(crawl.SCREEN_IDS == want, f"a seed with {seed_doc or 'no screen_ids'} is walked with SCREEN_IDS {want}",
              str(crawl.SCREEN_IDS))

    src = open(crawl.__file__).read()
    check(src.count('doc["screen_ids"] = SCREEN_IDS') == 2, "a finished and a stopped walk both write screen_ids")

    check_reads()
    header = open(os.path.join(os.path.dirname(crawl.__file__), "../native/ios/coresim/sim_a11y.h")).read()
    check('SIM_A11Y_SILENT "error: the app did not answer' in header, "and the runner's words are the ones crawl.py looks for")

    if failures:
        print(f"{len(failures)} check(s) failed")
        sys.exit(1)
    print("all checks passed")


if __name__ == "__main__":
    main()
