"""The apps' descriptions, as build.py, run.py and report.py read them."""
import json
import os
import pathlib
import re
import subprocess
import sys

if sys.version_info < (3, 10):
    sys.exit(f"the real-app scripts need Python 3.10 or later, and this is {sys.version.split()[0]} ({sys.executable})")

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent.parent
APPS = pathlib.Path(os.environ.get("APKSIM_REALAPPS", HERE / "apps"))
PLATFORMS = ("iphonesimulator", "iphoneos")
NEEDED = {"name": str, "repo": str, "commit": str, "license": str, "ui": str, "scheme": str, "xcode": str, "configuration": str, "setup": list,
          "bundle_id": str, "network": str, "tasks": list}


def problems(app, folder):
    """What is wrong with an app.json."""
    found = [f"{k} is missing or no {t.__name__}" for k, t in NEEDED.items() if not isinstance(app.get(k), t)]
    if found:
        return found
    found += [f"{k} is empty" for k in NEEDED if app[k] in ("", None)]
    if app["name"] != folder:
        found.append(f"name is {app['name']!r}, the folder {folder!r}")
    if not re.fullmatch(r"\w[\w.-]*", app["name"]):
        found.append("name: letters, digits, `.`, `-` and `_`")
    if not re.fullmatch("[0-9a-f]{40}", app["commit"]):
        found.append("commit is no full SHA")
    if not app["repo"].startswith("https://"):
        found.append("repo is no https address")
    if app["ui"] not in ("SwiftUI", "UIKit", "mixed", "ObjC"):
        found.append("ui: SwiftUI, UIKit, mixed or ObjC")
    if app["network"] not in ("none", "mock"):
        found.append("network: none or mock")
    if bool(app.get("project")) == bool(app.get("workspace")):
        found.append("either project or workspace")
    tasks = app["tasks"]
    if not tasks or not all(isinstance(t, dict) and re.fullmatch(r"\w[\w.-]*", str(t.get("id", ""))) and t.get("what") for t in tasks):
        found.append("tasks: each with an id and with what it does")
    elif len({t["id"] for t in tasks}) != len(tasks):
        found.append("two tasks have one id")
    return found


def load(names=()):
    """{name: app.json} of the apps with these names, or of all."""
    apps = {}
    for f in sorted(APPS.glob("*/app.json"), key=lambda f: f.parent.name.lower()):
        try:
            app = json.loads(f.read_text(encoding="utf-8"))
        except ValueError as e:
            raise SystemExit(f"{f}: {e}")
        if wrong := problems(app, f.parent.name):
            raise SystemExit(f"{f}: {'; '.join(wrong)}")
        apps[app["name"]] = app
    if unknown := set(names) - set(apps):
        raise SystemExit(f"no such app: {', '.join(sorted(unknown))}")
    return {n: a for n, a in apps.items() if not names or n in names}


def git_commit(folder=ROOT):
    if os.environ.get("REALAPPS_LAB_COMMIT"):
        return os.environ["REALAPPS_LAB_COMMIT"]
    r = subprocess.run(["git", "-C", str(folder), "rev-parse", "HEAD"], capture_output=True, text=True)
    return r.stdout.strip()


def artifact(name, platform):
    """What build.py calls a build, and the only name that run.py takes it by."""
    return f"{name}-{platform}{'.ipa' if platform == 'iphoneos' else '.app.zip'}"


def write_json(path, value):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
