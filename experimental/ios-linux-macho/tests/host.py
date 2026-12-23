#!/usr/bin/env python3
"""Tests the ELF host (loader, Objective-C runtime, GCD, C library shims, exits) without the frameworks.

  tests/host.py build       compiles the check (clang and ld64.lld 18, any CPU) into $APKSIM_IOS_BUILD or build/, below host-check/
  tests/host.py run         runs it: on arm64 Linux, or through ./run-dev.sh --exec python3 tests/host.py run
"""
import os
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
OUT = pathlib.Path(os.environ.get("APKSIM_IOS_BUILD", HERE.parent / "build"))
DIR = OUT / "host-check"
# Each is an app of its own: tests/host/NAME.m, run to the end. APX_NO_ARC in the file: compiled without ARC.
CHECKS = ["ObjcCheck", "MemoryCheck", "GcdCheck", "StressCheck"]
# Misuse that ends an app on iOS too: the check, its HOSTCHECK_CRASH, what the report says.
CRASHES = [
    ("MemoryCheck", "weak", "Cannot form weak reference to instance"),
    ("GcdCheck", "once", "dispatch_once"),
    ("GcdCheck", "target", "dispatch_sync called on queue"),
]


def build():
    sys.path.insert(0, str(HERE.parent))
    import build as b
    app = DIR / "HostCheck.app"
    app.mkdir(parents=True, exist_ok=True)
    tbd = DIR / "host.tbd"
    names = sorted(b.host_symbols() | {"_OBJC_CLASS_$_NSObject", "_OBJC_METACLASS_$_NSObject", "_OBJC_CLASS_$_NSString",
                                       "___CFConstantStringClassReference"})
    tbd.write_text("--- !tapi-tbd\ntbd-version:     4\ntargets:         [ arm64-ios ]\ninstall-name:    '/usr/lib/libobjc.A.dylib'\n"
                   "exports:\n  - targets:         [ arm64-ios ]\n    symbols:         [ " + ", ".join(f"'{n}'" for n in names) + " ]\n...\n")
    cc = [b.tool("clang"), *b.MACHO, "-Wno-objc-root-class", "-Wno-objc-protocol-method-implementation"]
    link = [b.tool("ld64.lld"), "-arch", "arm64", "-platform_version", "ios", "15.0", "17.0", "-fixup_chains"]
    for cmd in ([*cc, "-fno-objc-arc", "-c", HERE / "host" / "MiniKit.m", "-o", DIR / "MiniKit.o"],
                [*cc, "-fobjc-arc", "-c", HERE / "host" / "HostCheck.m", "-o", DIR / "HostCheck.o"],
                [*link, "-dylib", "-undefined", "dynamic_lookup", "-install_name", "/usr/lib/libobjc.A.dylib", "-o", DIR / "MiniKit.dylib", DIR / "MiniKit.o"],
                [*link, "-e", "_main", "-o", app / "HostCheck", DIR / "HostCheck.o", tbd]):
        subprocess.run([str(c) for c in cmd], check=True)
    for name in CHECKS:
        # What the host lacks is bound at launch, as for a real app: a gap, and a check that fails.
        src, obj, own = HERE / "host" / f"{name}.m", DIR / f"{name}.o", DIR / f"{name}.app"
        own.mkdir(parents=True, exist_ok=True)
        arc = "-fno-objc-arc" if b"APX_NO_ARC" in src.read_bytes() else "-fobjc-arc"
        for cmd in ([*cc, arc, "-c", src, "-o", obj], [*link, "-e", "_main", "-undefined", "dynamic_lookup", "-o", own / name, obj, DIR / "MiniKit.dylib"]):
            subprocess.run([str(c) for c in cmd], check=True)
        (own / "Info.plist").write_text('<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key>'
                                        f"<string>{name}</string><key>CFBundleIdentifier</key><string>dev.apksim.{name.lower()}</string></dict></plist>")
    (app / "Info.plist").write_text('<?xml version="1.0"?><plist version="1.0"><dict><key>Nested</key><dict><key>CFBundleExecutable</key>'
                                    "<string>wrong</string></dict><key>CFBundleExecutable</key><string>HostCheck</string>"
                                    "<key>CFBundleIdentifier</key><string>dev.apksim.hostcheck</string></dict></plist>")
    print(f"built {app}")


def launch(*args, app="HostCheck", **env):
    r = subprocess.run([OUT / "apksim-ios-linux", "--timeout", "60", *args, DIR / f"{app}.app"], text=True, errors="replace",
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env={**os.environ, "APKSIM_IOS_KIT": str(DIR / "MiniKit.dylib"), **env})
    return r.returncode, r.stdout


def run():
    bad = 0

    def check(what, ok, text):
        nonlocal bad
        print(("ok   " if ok else "FAIL ") + what)
        if not ok:
            bad += 1
            print(text)

    rc, text = launch()
    check("runtime, GCD and C library", rc == 0 and " 0 failed" in text and "exit 0: the app called exit" in text, f"status {rc}\n{text}")
    if "-v" in sys.argv:
        print(text)
    for name in CHECKS:
        rc, text = launch(app=name)
        check(name, rc == 0 and " 0 failed" in text and "gap:" not in text, f"status {rc}\n{text}")
    for name, kind, wants in CRASHES:
        rc, text = launch(app=name, HOSTCHECK_CRASH=kind)
        check(f"{name}: {kind}", rc == 134 and wants in text, f"status {rc}, wanted 134 and {wants}\n{text}")
    for kind, status, wants in (("null", 134, ["native crash: Segmentation fault in HostCheck`main", "#1"]),
                                ("selector", 0, ["gap: -[Doc neverHeardOf]", "known gaps in this run"]),
                                ("assert", 134, ["Assertion failed: (0 == 1), function main, file HostCheck.m, line 1."]),
                                ("sync", 134, ["dispatch_sync called on queue"]),
                                ("hang", 124, ["exit 124: --timeout 1 reached"])):
        rc, text = launch(*(["--timeout", "1"] if kind == "hang" else []), HOSTCHECK_CRASH=kind)
        check(kind, rc == status and all(w in text for w in wants), f"status {rc}, wanted {status} and {wants}\n{text}")
    sys.exit(1 if bad else 0)


{"build": build, "run": run}[sys.argv[1] if len(sys.argv) > 1 else "run"]()
