#!/usr/bin/env python3
"""Puts the results of run.py together: results.json, which is kept in the repository, and docs/ios-real-apps.md, which is made from it.

  report.py --results DIR... --builds DIR...
                               takes what run.py and build.py wrote there into results.json, and writes the page
  report.py                    writes the page again, from results.json
  report.py --check            fails when the page is not what results.json and the apps' descriptions make of it
         [--file results.json] [--page docs/ios-real-apps.md]

Everything known of an app is replaced by what the new results say, and never a part of it: a run that looks better cannot be put together from several.
"""
import argparse
import collections
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import common  # noqa: E402

KEPT = ("commit", "status", "reason", "tasks", "gaps", "first_frame_ms", "peak_memory_mb", "attempts", "counted", "date", "run", "about", "crash",
        "launched_twice")
RUNS = {"apple": "Apple's simulator", "linux": "Linux", "linux-device": "Linux, build for the device"}


def run_of(r):
    return "apple" if r["runner"] == "coresim" else "linux-device" if r["platform"] == "iphoneos" else "linux"


def files(folders, pattern):
    return sorted(f for folder in folders for f in pathlib.Path(folder).rglob(pattern))


def collect(results, builds):
    """{app: {"build": ..., "runs": {run: ...}}} of the files in these folders. An app's build can leave anything in those of the builds, so of them
    only NAME/NAME.build.json is read, and nothing there is taken for a result."""
    found = collections.defaultdict(lambda: {"build": None, "runs": {}})
    for f in files(builds, "*.build.json"):
        r = json.loads(f.read_text(encoding="utf-8"))
        if f.parent.name == r["app"] and f.name == f"{r['app']}.build.json":
            found[r["app"]]["build"] = {"commit": r["commit"], "xcode": r["xcode"], "configuration": r["configuration"], "date": r["date"],
                                        "why": {p: b["why"][:600] for p, b in r["builds"].items() if not b["ok"]}}
    for f in files(results, "*.json"):
        r = json.loads(f.read_text(encoding="utf-8"))
        if r.get("schema") == 1 and f.stem == r["app"]:
            if run_of(r) in found[r["app"]]["runs"]:
                raise SystemExit(f"{f}: a second result of {r['app']} on {run_of(r)}; give the results of one run")
            kept = {k: r[k] for k in KEPT if r.get(k) not in (None, "", [], {})}
            kept["tasks"] = {i: {k: (v[:40] if k == "screen" else v) for k, v in t.items() if k in ("status", "reason", "screen") and v} for i, t in r["tasks"].items()}
            found[r["app"]]["runs"][run_of(r)] = kept
    return dict(found)


def cell(text):
    return " ".join(str(text).split()).replace("\\", "\\\\").replace("|", "\\|").replace("<", "&lt;").replace("{{", "{ {")


def short(text, n):
    text = " ".join(str(text).split())
    return text if len(text) <= n else text[:n - 1] + "\u2026"


def cause(text):
    """The reason of a crash without the frames of the stack before it: those are in the run's log."""
    return re.sub(r"(\(status -?\d+\) (?:during `[^`]*`|while it started[^:]*): ).*?\[apksim\] exit -?\d+: ", r"\1", " ".join(text.split()))


def count(n, what):
    return f"{n} {what}{'' if n == 1 else 's'}"


def first(text):
    return text[:1].upper() + text[1:]


def link(url):
    """A run of the workflow. Not a commit: those of a branch are gone once it is merged."""
    return f"[run {url.rpartition('/')[2]}]({url})" if url.startswith("https://") else cell(url)


class Report:
    def __init__(self, apps, results):
        self.apps, self.results = apps, results

    def run(self, app, run):
        """The result, if it is of the commit that app.json names."""
        r = self.results.get(app["name"], {}).get("runs", {}).get(run)
        return r if r and r["commit"] == app["commit"] else None

    def status(self, app, task, run):
        r = self.run(app, run)
        return r["tasks"].get(task, {}).get("status", "not run") if r else "not run"

    def word(self, app, task, run):
        s = self.status(app, task, run)
        r = self.run(app, run)
        if s == "not run" or not r:
            return "not run"
        if r["status"] == "no build":
            return "no build"
        return {"pass": "yes", "fail": "**no**"}.get(s, s) + (" (2nd try)" if s == "pass" and r.get("counted", 1) > 1 else "")

    def judge(self, app, task):
        """What a task says about the Linux runner: same, worse, unknown (Linux did not run it), faulty (Apple's simulator fails it), or no Apple run."""
        apple, linux = self.status(app, task, "apple"), self.status(app, task, "linux")
        r = self.run(app, "apple")
        if apple == "not run" or r["status"] in ("no build", "error", "did not start"):
            return "no-apple"
        if apple != "pass":
            return "faulty"
        return "same" if linux == "pass" else "unknown" if linux == "not run" or self.run(app, "linux")["status"] in ("error", "no build") else "worse"

    def text(self):
        apps = list(self.apps.values())
        judged = {(a["name"], t["id"]): self.judge(a, t["id"]) for a in apps for t in a["tasks"]}
        n = collections.Counter(judged.values())
        counted = n["same"] + n["worse"]
        tried = sum(j == "worse" and self.status(a, t["id"], "linux") == "fail" for a in apps for t in a["tasks"] for j in [judged[a["name"], t["id"]]])
        whole = [a for a in apps if {judged[a["name"], t["id"]] for t in a["tasks"]} == {"same"}]
        comparable = [a for a in apps if {judged[a["name"], t["id"]] for t in a["tasks"]} & {"same", "worse"}]
        out = ["# Real iOS apps on the Linux runner", "",
               "<!-- Made by experimental/ios-linux-macho/realapps/report.py from results.json beside it. Change those, not this page. -->", "",
               "Published open-source iOS apps, built by Xcode from a fixed commit of their own repositories and used as a person would: taps, typing and",
               "swipes, and then a look at whether the thing is there, often after a relaunch. The same file and the same steps run on Apple's iOS Simulator and",
               "on [the Linux runner](../experimental/ios-linux-macho/README.md), which has none of Apple's frameworks.", "", "## Result", ""]
        if counted:
            out += [f"**{n['same']} of {counted} tasks that work on Apple's simulator work on Linux too**, in {count(len(comparable), 'app')}. "
                    f"{count(len(whole), 'app')} {'does' if len(whole) == 1 else 'do'} all of {'its' if len(whole) == 1 else 'their'} tasks there.", ""]
        else:
            out += ["There is no task yet with a result from both.", ""]
        out += ["| | Tasks |", "|---|---:|",
                f"| Work on both | {n['same']} |", f"| Work on Apple's simulator and fail on Linux | {tried} |",
                f"| Work on Apple's simulator and are not reached on Linux: the app did not start, or ended or stopped in a task before | {n['worse'] - tried} |",
                f"| Fail on Apple's simulator: a faulty flow or build, which counts neither way | {n['faulty']} |",
                f"| No result from Apple's simulator (no run, no build, or the app did not start there), so not counted | {n['no-apple']} |",
                f"| No result from Linux, so not counted | {n['unknown']} |", f"| All, in {count(len(apps), 'app')} | {sum(n.values())} |", ""]
        device = [(a, t["id"]) for a in apps for t in a["tasks"] if judged[a["name"], t["id"]] in ("same", "worse", "unknown") and self.run(a, "linux-device")
                  and self.run(a, "linux-device")["status"] not in ("no build", "error")]
        if device:
            good = sum(self.status(a, t, "linux-device") == "pass" for a, t in device)
            out += [f"The build for a real device (`iphoneos`, unsigned) ran on Linux as well, where it could be made: {good} of {len(device)} such tasks.", ""]
        def repeated(run):
            rs = [r for r in (self.run(a, run) for a in apps) if r]
            return f"{count(sum(r.get('attempts', 0) > 1 for r in rs), 'app')} repeated, {sum(r.get('counted', 0) > 1 for r in rs)} of them with the second run counted"
        out += ["A run with a failure is repeated once from a fresh install, on both alike, and the better one counts, the first if they are alike. "
                f"On Linux {repeated('linux')}; on Apple's simulator {repeated('apple')}. \"2nd try\" marks the tasks of a second run that counts.", "", "## Apps", "",
                "| App | Interface | License | Commit | Linux | First frame, Linux / Apple | Peak memory, Linux / Apple |", "|---|---|---|---|---|---|---|"]
        for a in apps:
            js = [judged[a["name"], t["id"]] for t in a["tasks"]]
            known = sum(j in ("same", "worse") for j in js)
            runs = [self.run(a, r) or {} for r in ("linux", "apple")]
            def pair(key, unit, runs=runs):
                def one(r):
                    if not r or not any(t["status"] == "pass" for t in r["tasks"].values()):  # a black screen is quick and small
                        return "\u2013"
                    if unit == "ms" and r.get("launched_twice"):
                        return "launched twice"
                    return "\u2013" if not r.get(key) else f"{r[key] / 1000:.0f} s" if unit == "ms" and r[key] >= 10000 else f"{r[key]} {unit}"
                return " / ".join(map(one, runs))
            out.append(f"| [{a['name']}](#{a['name'].lower().replace('.', '')}) | {a['ui']} | {cell(a['license'])} | [{a['commit'][:8]}]({a['repo'].removesuffix('.git')}/tree/{a['commit']}) | "
                       + (f"{js.count('same')} of {known}" if known else "not counted") + f" | {pair('first_frame_ms', 'ms')} | {pair('peak_memory_mb', 'MB')} |")
        out += ["", "The times and sizes are no race. Apple's time is from `simctl launch` to the first window on a hosted Mac, for the first app of each Mac soon after the",
                "simulator's boot: most of it is that Mac, and it says nothing of an iPhone or of a simulator at rest. \"Launched twice\" means that `simctl` gave no answer",
                "for two minutes and was asked again, which leaves no time worth giving. Apple's memory is without the simulator's own processes; on Linux the one process",
                "has the frameworks in it. Each is the figure of one run, and an app of which no task worked has none.", "", "## Tasks", ""]
        for a in apps:
            out += [f"### {a['name']}", ""]
            extra = any(self.run(a, "linux-device") for _ in [0])
            out += ["| Task | Apple's simulator | Linux |" + (" Linux, device build |" if extra else ""), "|---|---|---|" + ("---|" if extra else "")]
            for t in a["tasks"]:
                row = [f"`{t['id']}`: {cell(first(t['what']))}"] + [self.word(a, t["id"], r) for r in RUNS if r != "linux-device" or extra]
                if judged[a["name"], t["id"]] == "faulty":
                    row[0] += " *(not counted)*"
                out.append("| " + " | ".join(row) + " |")
            out.append("")
            for run, title in RUNS.items():
                r = self.run(a, run)
                if not r:
                    continue
                if r["status"] != "ran" or r.get("reason"):
                    out += [f"- {title}, {'stopped' if r['status'] == 'ran' else r['status']}: {cell(short(cause(r.get('reason', '')), 400))}"]
                for i, t in r["tasks"].items():
                    if t["status"] == "fail":
                        same = run == "linux-device" and (self.run(a, "linux") or {"tasks": {}})["tasks"].get(i, {}).get("reason") == t.get("reason")
                        out += [f"- {title}, `{i}`: the same"] if same else [f"- {title}, `{i}`: {cell(short(cause(t.get('reason', '')), 400))}"
                                + (f" On the screen: {cell(short(', '.join(t['screen']), 300))}" if t.get("screen") else "")]
                if r.get("crash") and not any(r["crash"] in t.get("reason", "") for t in r["tasks"].values()):
                    out += [f"- {title}, crash: {cell(short(r['crash'], 300))}"]
            if out[-1]:
                out.append("")
        gaps = collections.defaultdict(list)
        for a in apps:
            for g in sorted({g for run in ("linux", "linux-device") for g in (self.run(a, run) or {}).get("gaps", [])}):
                gaps[g].append(a["name"])
        out += ["## Known gaps", "", "What the Linux runner itself wrote down as missing while these apps ran (`gaps`), whether or not a task failed by it:", ""]
        out += [f"- {cell(short(g, 200))}: {', '.join(names)}" for g, names in sorted(gaps.items(), key=lambda x: (-len(x[1]), x[0]))] or ["- none"]
        out += ["", "## What is not tested", "",
                "- Only what the tasks say. Nobody compares the pictures: a screen that looks wrong and can be used passes.",
                "- Apps that need an account, a payment or a server are not in here, and nothing here has a network.",
                "- System prompts (notifications, photos, location): the permissions are given before the launch on both.",
                "- iPads, landscape, other languages than English, dark mode, widgets, extensions and watch apps.",
                "- Real devices. Apple's side is the iOS Simulator; the build for the device runs on Linux only.",
                "- The Linux results are from arm64 machines. x86_64, where the runner is emulated, is not in them.",
                "- The apps were chosen because they can be tested this way, so the share says nothing about all apps of the App Store.", "", "## Runs", ""]
        for run, title in RUNS.items():
            made = collections.defaultdict(list)
            for a in apps:
                if r := self.run(a, run):
                    about = r.get("about", {})
                    with_ = ", ".join(filter(None, [about.get("system"), about.get("device"), f"macOS {about['macos']}" if about.get("macos") else "", about.get("xcode"),
                                                    f"runner image of {link(about['image'])}" if about.get("image") else ""]))
                    made[r.get("date", "?")[:10], link(r["run"]) if r.get("run") else "not run by the workflow", with_].append(a["name"])
            for (date, where, with_), names in sorted(made.items()):
                out.append(f"- {title}: {date}, {where}{', ' + with_ if with_ else ''}: {', '.join(names)}")
            if not made:
                out.append(f"- {title}: no run")
        xcodes = collections.defaultdict(list)
        for a in apps:
            if (b := self.results.get(a["name"], {}).get("build")) and b["commit"] == a["commit"]:
                xcodes[b["xcode"], b["configuration"]].append(a["name"])
                for p, why in b["why"].items():
                    out.append(f"- {a['name']} did not build for {p}: {cell(short(why, 300))}")
        out += [f"- Built with Xcode {x}, {c}: {', '.join(names)}" for (x, c), names in sorted(xcodes.items())]
        out += ["", "How to run it, and how to add an app: [realapps](../experimental/ios-linux-macho/realapps/README.md).", ""]
        return "\n".join(out)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--results", type=pathlib.Path, nargs="+")
    p.add_argument("--builds", type=pathlib.Path, nargs="+", default=[])
    p.add_argument("--file", type=pathlib.Path, default=common.HERE / "results.json")
    p.add_argument("--page", type=pathlib.Path, default=common.ROOT / "docs/ios-real-apps.md")
    p.add_argument("--check", action="store_true")
    a = p.parse_args()
    apps = common.load()
    results = json.loads(a.file.read_text(encoding="utf-8")) if a.file.exists() else {}
    if a.results:
        new = {n: r for n, r in collect(a.results, a.builds).items() if r["runs"]}
        if unknown := set(new) - set(apps):
            raise SystemExit(f"results of apps that are not in apps/: {', '.join(sorted(unknown))}")
        if not new:
            raise SystemExit("there are no results")
        results = {n: r for n, r in sorted({**results, **new}.items(), key=lambda x: x[0].lower()) if n in apps}
    text = Report(apps, results).text()
    if a.check:
        if not a.page.exists() or a.page.read_text(encoding="utf-8") != text:
            raise SystemExit(f"{a.page} is out of date: python3 {pathlib.Path(__file__).resolve().relative_to(common.ROOT)}")
        return print(f"{a.page.name} is what the results say")
    if a.results:
        common.write_json(a.file, results)
    a.page.parent.mkdir(parents=True, exist_ok=True)
    a.page.write_text(text, encoding="utf-8")
    print(f"wrote {a.page}")


if __name__ == "__main__":
    main()
