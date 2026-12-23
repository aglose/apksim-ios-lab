#!/usr/bin/env python3
"""Checks what the runner does with damaged and hostile files: archives, property lists and Mach-O images.

Builds runtime/archive.c and runtime/macho.c for this machine with address and undefined-behaviour sanitizers, so it needs
only a C compiler, zlib's headers and Python: no arm64 and no frameworks.

  tests/loader.py [MUTATIONS [APPS]]     APPS: a folder with .ipa files built here, instead of build/apps, where none are needed
"""
import concurrent.futures
import io
import os
import pathlib
import plistlib
import random
import struct
import subprocess
import sys
import tempfile
import warnings
import zipfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent
failed = 0
warnings.filterwarnings("ignore", "Duplicate name")


def check(what, ok, detail=""):
    global failed
    if not ok:
        failed += 1
        print(f"FAIL {what}: {detail}")


def main():
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 4000
    with tempfile.TemporaryDirectory() as t:
        t = pathlib.Path(t)
        exe = t / "loader_fuzz"
        cc = os.environ.get("CC") or ("clang" if subprocess.run(["which", "clang"], stdout=subprocess.DEVNULL).returncode == 0 else "cc")
        subprocess.run([cc, "-g", "-O1", "-std=gnu11", "-Wall", "-Wextra", "-D_GNU_SOURCE", "-DAPX_FUZZ", "-fsanitize=address,undefined",
                        "-fno-sanitize-recover=undefined", "-fno-sanitize=alignment", HERE / "loader_fuzz.c", ROOT / "runtime/macho.c",
                        ROOT / "runtime/archive.c", "-o", exe, "-lz", "-ldl", "-lpthread"], check=True)
        # GCC's undefined-behaviour sanitizer does not name itself, and ends with 1 as a refusal does.
        env = {**os.environ, "ASAN_OPTIONS": "detect_leaks=0", "UBSAN_OPTIONS": "exitcode=99"}

        def run(*args):
            r = subprocess.run([exe, *map(str, args)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", env=env)
            if r.returncode not in (0, 1) or "Sanitizer" in r.stdout:
                check(" ".join(map(str, args[:2])), False, r.stdout[-2500:])
            return r.returncode, r.stdout.strip()

        def archive(entries, name="a.zip", edit=None):
            b = io.BytesIO()
            with zipfile.ZipFile(b, "w", zipfile.ZIP_DEFLATED) as z:
                for path, data, mode in entries:
                    i = zipfile.ZipInfo(path)
                    i.external_attr = mode << 16
                    i.compress_type = zipfile.ZIP_DEFLATED
                    z.writestr(i, data)
            p = t / name
            p.write_bytes(edit(b.getvalue()) if edit else b.getvalue())
            return p
        n = iter(range(10 ** 6))

        def unzip(entries, edit=None):
            box = t / f"box{next(n)}"
            (box / "out").mkdir(parents=True)
            rc, text = run("unzip", archive(entries, edit=edit), box / "out")
            outside = [p for p in box.rglob("*") if box / "out" not in p.parents and p != box / "out"]
            check("nothing outside the folder", not outside, str(outside))
            return rc, text, box / "out"
        F, X, L = 0o100644, 0o100755, 0o120777
        info = plistlib.dumps({"CFBundleExecutable": "A"})

        rc, text, out = unzip([("Payload/A.app/Info.plist", info, F), ("Payload/A.app/A", b"x" * 100000, X),
                               ("Payload/A.app/link", b"A", L), ("Payload/A.app/empty/", b"", 0o40755)])
        app = out / "Payload/A.app"
        check("a good archive", rc == 0 and (app / "A").read_bytes() == b"x" * 100000 and os.access(app / "A", os.X_OK) and
              os.readlink(app / "link") == "A" and (app / "empty").is_dir(), text)
        check("find the app", run("app", out) == (0, str(app)), run("app", out)[1])
        for what, entries, message in (
                ("..", [("../evil", b"x", F)], "unsafe path"), ("inner ..", [("a/../../evil", b"x", F)], "unsafe path"),
                ("absolute", [("/evil", b"x", F)], "unsafe path"), ("absolute link", [("l", b"/etc", L)], "outside"),
                ("escaping link", [("a/l", b"../../x", L)], "outside"), ("through a link", [("l", b".", L), ("l", b"x", F)], "twice"),
                ("down through a link", [("d", b"..", L)], "outside"), ("twice", [("a", b"1", F), ("a", b"2", F)], "twice")):
            rc, text, out = unzip(entries)
            check(what, rc == 1 and message in text, f"{rc} {text}")
        good = [("a/b", b"hello" * 100, F)]
        for what, edit, message in (
                ("password", lambda b: b.replace(b"PK\1\2\x14\3\x14\0\0\0", b"PK\1\2\x14\3\x14\0\1\0"), "password"),
                ("no zip", lambda b: b"x" * 500, "not a zip"), ("cut", lambda b: b[:len(b) // 2], "not a zip"),
                ("checksum", lambda b: b[:40] + bytes([b[40] ^ 255]) + b[41:], "damaged")):
            rc, text, out = unzip(good, edit)
            check(what, rc == 1 and message in text, f"{rc} {text}")

        # Export and import again.
        data = t / "data"
        for p, c in (("Documents/a/notes.txt", b"n" * 5000), ("Documents/empty", b""), ("Library/Preferences/x.plist", info),
                     ("Library/Caches/big", b"no"), ("tmp/t", b"t")):
            (data / p).parent.mkdir(parents=True, exist_ok=True)
            (data / p).write_bytes(c)
        os.symlink("a/notes.txt", data / "Documents/inside")
        os.symlink("/etc/passwd", data / "Documents/outside")
        rc, text = run("zip", t / "export.zip", data)
        with zipfile.ZipFile(t / "export.zip") as z:
            names = set(z.namelist())
            check("export", rc == 0 and z.testzip() is None and "Documents/a/notes.txt" in names and "Documents/inside" in names and
                  not any("Caches" in x or "outside" in x for x in names), f"{text} {names}")
        (t / "again").mkdir()
        rc, text = run("unzip", t / "export.zip", t / "again")
        check("import", rc == 0 and (t / "again/Documents/a/notes.txt").read_bytes() == b"n" * 5000 and (t / "again/Documents/inside").is_symlink(), text)

        # Property lists.
        d = {"Before": [1, {"Name": "inner"}], "Name": "Ünï & <x>", "Long": "y" * 300, "Number": 5, "After": {"Name": "later"}}
        for fmt in (plistlib.FMT_XML, plistlib.FMT_BINARY):
            p = t / "i.plist"
            p.write_bytes(plistlib.dumps(d, fmt=fmt))
            check(f"plist {fmt}", run("plist", p, "Name") == (0, d["Name"]) and run("plist", p, "Long")[1] == d["Long"] and
                  run("plist", p, "Number")[0] == 1 and run("plist", p, "Missing")[0] == 1, run("plist", p, "Name")[1])
        rng = random.Random(1)

        def mutated(seed):
            r = random.Random(seed)
            zip_ = r.random() < .5
            b = bytearray((t / ("export.zip" if zip_ else "i.plist")).read_bytes())
            for _ in range(r.randint(1, 5)):
                at = r.randrange(len(b)) if r.random() < .5 else len(b) - 1 - r.randrange(min(len(b), 120))
                b[at] = r.choice([0, 255, 127, r.randrange(256)])
            p = t / f"m{seed}"
            p.write_bytes(b)
            if zip_:
                (t / f"o{seed}").mkdir()
                run("unzip", p, t / f"o{seed}")
            else:
                run("plist", p, "Name")
        # One field of a load command changed at a time; what the segment is called, and the message.
        def segment(name, field, value):
            b = bytearray(thin)
            at = 32
            for _ in range(struct.unpack_from("<I", b, 16)[0]):
                cmd, size = struct.unpack_from("<2I", b, at)
                if cmd == 0x19 and b[at + 8:at + 24].rstrip(b"\0") == name:
                    struct.pack_into("<Q", b, at + 24 + 8 * field, value)
                at += size
            p = t / "edited"
            p.write_bytes(b)
            return run("macho", 1, 1, p)
        with zipfile.ZipFile(ROOT / "fixtures/DemoApp.ipa") as z:
            thin = z.read("Payload/DemoApp.app/DemoApp")
        for what, args in (("contents without memory", (b"__DATA", 1, 0)), ("contents larger than memory", (b"__DATA", 1, 16)),
                           ("past the address space", (b"__DATA", 0, 2 ** 64 - 4096)), ("past the file", (b"__TEXT", 2, 2 ** 63))):
            rc, text = segment(*args)
            check(what, rc == 1 and "damaged" in text, text)
        jobs = os.cpu_count() or 2
        fixtures = []
        for f in ("DemoApp", "MultiScreenApp"):
            with zipfile.ZipFile(ROOT / "fixtures" / f"{f}.ipa") as z:
                (t / f).write_bytes(z.read(f"Payload/{f}.app/{f}"))
                fixtures.append(t / f)
        (t / "Fat").write_bytes(struct.pack(">7I", 0xcafebabe, 1, 0x0100000c, 0, 4096, len(thin), 12).ljust(4096, b"\0") + thin)
        # Built here: two apps with chained fixups, and a library in the form older Xcodes linked, whichever the fixtures have.
        alone = 0
        apps = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "build" / "apps"
        for q in sorted(apps.glob("*.ipa")):
            with zipfile.ZipFile(q) as z:
                libs = [n for n in z.namelist() if ".app/Frameworks/" in n and n.endswith(".framework/Base")]
                if not any(".app/Frameworks/" in n for n in z.namelist()) and alone < 2:
                    libs = [f"Payload/{q.stem}.app/{q.stem}"]  # an app with frameworks does not load without its bundle
                    alone += 1
                for n in libs:
                    (t / f"{q.stem}-binary").write_bytes(z.read(n))
                    fixtures.append(t / f"{q.stem}-binary")
        if len(sys.argv) > 2:
            check(f"apps in {apps}", len(fixtures) > 4, f"only {[f.name for f in fixtures]}")
        with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
            list(pool.map(mutated, [rng.randrange(1 << 40) for _ in range(count // 10)]))
            # In runs of 2000: a loaded image keeps its file mapped, and thousands of mappings make each new one slow.
            for r in pool.map(lambda a: run("macho", a[1] * 1000003 + 1, 2000, a[0]), [(f, j) for f in [*fixtures, t / "Fat"] for j in range(max(1, count // 2000))]):
                check("loads", r[0] == 0, r[1])
        print(run("macho", 1, 200, fixtures[0])[1])
    print("loader check:", f"{failed} failed" if failed else f"ok ({count} mutations per image)")
    sys.exit(1 if failed else 0)


main()
