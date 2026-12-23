#!/usr/bin/env python3
"""Checks the readers of asset catalogs and nibs (frameworks/UIKit/resources/Apx*.c) on generated files, whole and
damaged.

Builds them for this machine with address and undefined-behaviour sanitizers, so it needs only a C compiler and Python:
no arm64 and no frameworks.

    tests/resources.py [MUTATIONS]
"""

import os
import pathlib
import re
import struct
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
KIT = HERE.parent / "frameworks/UIKit/resources"
sys.path.insert(0, str(HERE / "tools"))
import make_car  # noqa: E402
import make_nib  # noqa: E402

failed = 0


def check(what, ok, detail=""):
    global failed
    if not ok:
        failed += 1
        print(f"FAIL {what}: {detail}")


def photo(w, h, seed=0):
    return make_car.picture(
        w, h, lambda x, y: ((x * 7 + seed) & 255, (y * 5) & 255, (x * y + seed) & 255, 255 - (x + y) % 90)
    )


def flat(w, h, seed=0):
    return make_car.picture(
        w, h, lambda x, y: [(255, 0, 0, 255), (0, 200, 90, 128), (0, 0, 0, 0)][((x + seed) // 5 + y // 7) % 3]
    )


def catalogs(folder):
    """[(file, {(name, scale, idiom, dark): (picture, words of its description)})]"""
    c, want = make_car.Catalog(), {}
    for i, method in enumerate(make_car.METHODS):
        for chunks in (None, 9):
            if method == "rle" and chunks:
                continue
            pic = (flat if "palette" in method or method == "rle" else photo)(37, 29, i)
            name = f"{method}-{chunks}"
            c.image(name, pic, scale=2, method=method, chunks=chunks)
            want[name, 2, 1, 0] = pic, "37x29 scale 2 ARGB mode 2"
    big = photo(300, 280)
    c.image("big", big, scale=3)
    want["big", 1, 1, 0] = big, "scale 3"
    variants = {k: flat(20, 20, n) for n, k in enumerate(["1", "2", "3", "dark", "pad"])}
    for s in (1, 2, 3):
        c.image("choice", variants[str(s)], scale=s)
    c.image("choice", variants["dark"], scale=2, dark=True)
    c.image("choice", variants["pad"], scale=2, idiom="pad")
    want["choice", 1, 1, 0] = variants["1"], "scale 1"
    want["choice", 2, 1, 0] = variants["2"], "scale 2"
    want["choice", 3, 1, 0] = variants["3"], "scale 3"
    want["choice", 3, 1, 1] = variants["dark"], "scale 2"
    want["choice", 2, 2, 0] = variants["pad"], "scale 2"
    c.image("caps", flat(24, 16), scale=2, caps=(3, 5, 4, 6), mode="template")
    want["caps", 2, 1, 0] = flat(24, 16), "mode 1 caps 3 5 4 6 tile 0"
    c.image("tiles", flat(24, 16), scale=2, caps=(0, 5, 0, 6), tile=True, mode="original", align=(1, 2, 3, 4))
    want["tiles", 2, 1, 0] = flat(24, 16), "mode 0 caps 0 5 0 6 tile 1 align 1 2 3 4"
    gray = make_car.picture(33, 9, lambda x, y: (x * 7, x * 7, x * 7, 255 - y))
    c.image("gray", gray, scale=2, gray=True)
    want["gray", 2, 1, 0] = gray, "GA8"
    c.color("accent", (1, .5, .25, 1), dark=(.25, .5, 1, .5))
    c.data("text", b"{\"a\": 1}" * 40, "public.json", packed=True)
    c.data("plain", b"as it is", "public.text")
    c.file("doc", b"%PDF-1.4 not really", "PDF")
    (folder / "a.car").write_bytes(c.bytes())
    # Enough names for trees with several leaves.
    many, more = make_car.Catalog(page=256), {}
    for i in range(120):
        pic = flat(4, 4, i % 3)
        many.image(f"n{i}", pic, scale=1, method="raw")
        more[f"n{i}", 1, 1, 0] = pic, "4x4"
    (folder / "b.car").write_bytes(many.bytes())
    return [(folder / "a.car", want), (folder / "b.car", {k: more[k] for k in list(more)[::17]})]


def nibs(folder):
    n = make_nib
    title = n.label("Hello", (10, 20, 100, 30))
    root = n.view((0, 0, 393, 852), [title, n.button("Go", (0, 90, 80, 40)), n.switch(True)], autolayout=True)
    root.values["UIViewAutolayoutConstraints"] = n.pin(title, n.safe_area(root), top=8, bottom=None)
    nib = (
        n.Nib([root])
        .outlet("title", title)
        .attribute(title, "layer.cornerRadius", 4.5)
        .describe(title, label="Greeting")
    )
    nib.vary(title, "hidden", {(0, 0): 0, (2, 2): 1})
    folder.joinpath("a.nib").write_bytes(nib.data())
    board = n.Storyboard("Main", "nav")
    one = board.scene("one", n.controller("First"), n.view((0, 0, 393, 852), [title]))
    one.segue("Show", "two", "next", source=title)
    board.scene("two", n.controller("Second"), n.table((0, 0, 393, 852)))
    board.container("nav", "UINavigationController", [one])
    board.write(folder)
    return [folder / "a.nib", *sorted((folder / "Main.storyboardc").glob("*.nib"))]


def shown(path):
    """What the Python reader finds, in the driver's words."""
    f = make_nib.read(path.read_bytes())
    out = []
    for i in range(len(f.objects)):
        out.append(f"#{i} {f.name(i)}")
        for key, kind, v in f.of(i):
            if kind == make_nib.DATA:
                h = 2166136261
                for byte in v:
                    h = ((h ^ byte) * 16777619) & 0xFFFFFFFF
                v = f"{len(v)} {h:08x}"
            elif kind == make_nib.OBJECT:
                v = f"#{v}"
            elif kind in (make_nib.FLOAT, make_nib.DOUBLE):
                v = f"{v:g}"
            else:
                v = {make_nib.FALSE: 0, make_nib.TRUE: 1, make_nib.NIL: 0}.get(kind, v)
            out.append(f"  {key} {kind} {v}")
    return "\n".join(out)


def main():
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 1500
    with tempfile.TemporaryDirectory() as t:
        t = pathlib.Path(t)
        exe = t / "resources_fuzz"
        cc = os.environ.get("CC") or (
            "clang" if subprocess.run(["which", "clang"], stdout=subprocess.DEVNULL).returncode == 0 else "cc"
        )
        subprocess.run(
            [
                cc,
                "-g",
                "-O1",
                "-std=gnu11",
                "-Wall",
                "-Wextra",
                "-fsanitize=address,undefined",
                "-fno-sanitize-recover=undefined",
                HERE / "resources_fuzz.c",
                KIT / "ApxCar.c",
                KIT / "ApxCompress.c",
                KIT / "ApxNib.c",
                "-o",
                exe,
                "-lm",
            ],
            check=True,
        )

        def run(*args):
            r = subprocess.run(
                [exe, *map(str, args)],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                errors="replace",
                env={**os.environ, "ASAN_OPTIONS": f"detect_leaks={int(args[0] == 'fuzz')}", "UBSAN_OPTIONS": "exitcode=99"},
            )
            if r.returncode not in (0, 1) or "Sanitizer" in r.stdout:
                check(" ".join(map(str, args[:2])), False, r.stdout[-2500:])
            return r.returncode, r.stdout.strip()

        out, images = t / "out", 0
        files = catalogs(t)
        for path, want in files:
            for (name, scale, idiom, dark), (pic, words) in want.items():
                code, text = run("pixels", path, name, scale, idiom, dark, out)
                same = code == 0 and out.read_bytes() == b"".join(pic.rows)
                check(
                    f"image {name}@{scale} idiom {idiom} dark {dark}",
                    same and all(w in text for w in re.split(r" (?=[a-z]+ \d)", words)),
                    text if code or same else "other pixels: " + text,
                )
                images += 1
        car = files[0][0]
        for name, body, uti in (("text", b"{\"a\": 1}" * 40, "public.json"), ("plain", b"as it is", "public.text")):
            code, text = run("data", car, name, out)
            check(f"data {name}", code == 0 and text == uti and out.read_bytes() == body, text)
        _, text = run("car", car)
        check("colour", "accent @3 idiom 1 dark 0" in text and "space 1: 1.000 0.500 0.250 1.000" in text
              and "space 1: 0.250 0.500 1.000 0.500" in text, text[-600:])
        written = nibs(t)
        for path in written:
            _, text = run("nib", path)
            check(f"nib {path.name}", text == shown(path), text[:600])
        parsed = []
        for seed, some in enumerate([[f for f, _ in files], written]):
            parsed.append(run("fuzz", seed + 1, count, *some)[1])
        for bad in (
            b"",
            b"BOMStore",
            b"NIBArchive",
            b"BOMStore" + struct.pack(">6I", 1, 9, 32, 0xFFFFFFFF, 32, 0xFFFFFFFF),
        ):
            (t / "bad").write_bytes(bad)
            check("a short file", run("car", t / "bad")[0] == 1 and run("nib", t / "bad")[0] == 1)
    if failed:
        sys.exit(f"resources: {failed} failed")
    print(f"resources: {images} images, {len(written)} nibs, damaged catalogs: {parsed[0]}, damaged nibs: {parsed[1]}")


if __name__ == "__main__":
    main()
