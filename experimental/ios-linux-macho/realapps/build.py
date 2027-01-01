#!/usr/bin/env python3
"""Builds the apps from their own repositories, each at its commit, with Xcode: on a Mac, which real-apps.yml has from GitHub.

  build.py --out DIR [APP...]      DIR/NAME/ with NAME-iphonesimulator.app.zip, NAME-iphoneos.ipa if that builds too, NAME.build.json and NAME.log
  build.py --plan N [APP...]       the apps in at most N groups, as the matrix of a workflow

No certificate is used: a build for the simulator is signed ad hoc, as Xcode's own are, and one for the device not at all. What an app's repository
says runs here, so this belongs on a machine without secrets. Each app is built in a folder of its own, and only the four files above are taken from it. The results are not ours to hand out: they are kept as artifacts for a few days.
"""
import argparse
import datetime
import json
import os
import pathlib
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
import zipfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import common  # noqa: E402

LIMIT = 1500  # seconds for one step
SETTINGS = {
    "iphonesimulator": ["CODE_SIGN_IDENTITY=-", "CODE_SIGN_STYLE=Manual", "DEVELOPMENT_TEAM=", "PROVISIONING_PROFILE_SPECIFIER="],
    "iphoneos": ["CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "CODE_SIGN_IDENTITY="],
}
DESTINATION = {"iphonesimulator": "generic/platform=iOS Simulator", "iphoneos": "generic/platform=iOS"}


class Failed(Exception):
    pass


def step(log, what, command, cwd, env=None, shell=False):
    with open(log, "a", encoding="utf-8") as f:
        f.write(f"\n==== {what}: {command if shell else ' '.join(map(str, command))}\n")
        f.flush()
        try:
            code = subprocess.run(command, cwd=cwd, env={**os.environ, **(env or {})}, shell=shell, stdout=f, stderr=subprocess.STDOUT,
                                  stdin=subprocess.DEVNULL, timeout=LIMIT).returncode
        except subprocess.TimeoutExpired:
            raise Failed(f"{what}: not done after {LIMIT} s")
    if code:
        raise Failed(f"{what} ended with status {code}: {errors(log)}")


def errors(log):
    lines = pathlib.Path(log).read_text(encoding="utf-8", errors="replace").rpartition("\n==== ")[2].splitlines()
    said = list(dict.fromkeys(re.sub(r"^/\S*/", "", x.strip()) for x in lines if re.search(r"(^|\s)(fatal )?error:", x, re.I)))
    return " | ".join((said or [x for x in lines if x.strip()][-3:])[:4])[:900]


def fetch(app, src, log):
    src.mkdir()
    step(log, "git init", ["git", "init", "-q"], src)
    step(log, "git fetch", ["git", "fetch", "-q", "--depth", "1", app["repo"], app["commit"]], src)
    step(log, "git checkout", ["git", "-c", "advice.detachedHead=false", "checkout", "-q", "FETCH_HEAD"], src)
    step(log, "submodules", ["git", "submodule", "update", "-q", "--init", "--recursive", "--depth", "1"], src)
    head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=src, capture_output=True, text=True).stdout.strip()
    if head != app["commit"]:
        raise Failed(f"the checkout is {head}")


def find_app(products, platform, bundle_id):
    there = {}
    for plist in sorted(products.glob(f"*-{platform}/*.app/Info.plist")):
        there[plistlib.loads(plist.read_bytes()).get("CFBundleIdentifier")] = plist.parent
    if bundle_id not in there:
        raise Failed(f"no app {bundle_id} was built for {platform}, only {', '.join(map(str, there)) or 'nothing'}")
    return there[bundle_id]


def pack(bundle, target, platform):
    """With the links and modes that the files have. ditto would add files of its own."""
    prefix = "Payload/" if platform == "iphoneos" else ""
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for f in sorted(bundle.rglob("*")):
            name = prefix + str(f.relative_to(bundle.parent))
            if f.is_symlink():
                info = zipfile.ZipInfo(name)
                info.create_system, info.external_attr = 3, 0o120777 << 16
                z.writestr(info, os.readlink(f))
            elif f.is_file():
                z.write(f, name)


def build(app, out):
    name, log = app["name"], out / f"{app['name']}.log"
    log.write_text("")
    result = {"app": name, "commit": app["commit"], "xcode": app["xcode"], "configuration": app["configuration"],
              "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%MZ"), "builds": {}}
    began = time.monotonic()
    developer = f"/Applications/Xcode_{app['xcode']}.app/Contents/Developer"
    env = {"DEVELOPER_DIR": developer, "REALAPPS": "1", "NSUnbufferedIO": "YES"}
    with tempfile.TemporaryDirectory(prefix="realapps-", ignore_cleanup_errors=True) as tmp:
        src, derived = pathlib.Path(tmp, "src"), pathlib.Path(tmp, "derived")
        try:
            if app["network"] != "none":
                raise Failed("network `mock`: nothing provides a server yet")
            if not os.path.isdir(developer):
                raise Failed(f"this machine has no Xcode {app['xcode']}")
            fetch(app, src, log)
            for command in app["setup"]:
                step(log, "setup", command, src, env, shell=True)
        except Failed as e:
            result["builds"] = {p: {"ok": False, "why": str(e)} for p in common.PLATFORMS}
            return result
        where = ["-workspace", app["workspace"]] if app.get("workspace") else ["-project", app["project"]]
        for platform in common.PLATFORMS:
            start, file = time.monotonic(), out / common.artifact(name, platform)
            try:
                step(log, f"build for {platform}",
                     ["xcodebuild", *where, "-scheme", app["scheme"], "-configuration", app["configuration"], "-sdk", platform, "-destination",
                      DESTINATION[platform], "-derivedDataPath", derived, "-skipMacroValidation", "-skipPackagePluginValidation", "ARCHS=arm64",
                      "ONLY_ACTIVE_ARCH=NO", "COMPILER_INDEX_STORE_ENABLE=NO", *SETTINGS[platform], *app.get("xcodebuild", []), "build"], src, env)
                pack(find_app(derived / "Build/Products", platform, app["bundle_id"]), file, platform)
                result["builds"][platform] = {"ok": True, "file": file.name, "bytes": file.stat().st_size, "seconds": round(time.monotonic() - start)}
            except Failed as e:
                file.unlink(missing_ok=True)
                result["builds"][platform] = {"ok": False, "why": str(e)}
    result["seconds"] = round(time.monotonic() - began)
    return result


def one(app, out):
    """Builds it aside and then puts what is ours into out/NAME. Whatever happens, there is a result."""
    name = app["name"]
    with tempfile.TemporaryDirectory(prefix="realapps-out-", ignore_cleanup_errors=True) as aside:
        aside = pathlib.Path(aside)
        try:
            result = build(app, aside)
        except Exception as e:
            why = f"build.py failed: {type(e).__name__}: {e}"[:900]
            with open(aside / f"{name}.log", "a", encoding="utf-8") as f:
                f.write(traceback.format_exc())
            result = {"app": name, "commit": app["commit"], "xcode": app["xcode"], "configuration": app["configuration"],
                      "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%MZ"),
                      "builds": {p: {"ok": False, "why": why} for p in common.PLATFORMS}}
        shutil.rmtree(out / name, ignore_errors=True)
        (out / name).mkdir(parents=True)
        for file in [f"{name}.log", *(common.artifact(name, p) for p, b in result["builds"].items() if b["ok"])]:
            if (aside / file).is_file() and not (aside / file).is_symlink():
                shutil.copyfile(aside / file, out / name / file)
        common.write_json(out / name / f"{name}.build.json", result)
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--out", type=pathlib.Path)
    p.add_argument("--plan", type=int, metavar="N")
    p.add_argument("apps", nargs="*")
    a = p.parse_args()
    apps = common.load(a.apps)
    if a.plan:
        groups = [list(apps)[i::a.plan] for i in range(a.plan)]
        print(json.dumps([{"group": i, "apps": " ".join(g)} for i, g in enumerate(groups, 1) if g]))
        return
    if not a.out or sys.platform != "darwin" or not shutil.which("xcodebuild"):
        sys.exit("building takes --out DIR, and a Mac with Xcode")
    a.out = a.out.resolve()
    a.out.mkdir(parents=True, exist_ok=True)
    for name, app in apps.items():
        result = one(app, a.out)
        for platform, b in result["builds"].items():
            print(f"{'ok  ' if b['ok'] else 'FAIL'} {name} {platform}: " + (f"{b['bytes'] >> 10} KB, {b['seconds']} s" if b["ok"] else b["why"]), flush=True)
    # An app that does not build is a result, which the report shows: it does not keep the others from running.


if __name__ == "__main__":
    main()
