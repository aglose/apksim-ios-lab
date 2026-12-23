#!/usr/bin/env python3
"""Compiles the Swift overlays: what `import UIKit`, `import Dispatch` and so on add to our SDK's headers for Swift.

  overlays/build.py [modules] [objects] [NAME...]      default: modules, for all of MODULES; a name builds only that one

modules     what a Swift file needs to import them -> build/swift/lib/swift, a resource directory for swiftc:
            `swiftc -target arm64-apple-ios15.0 -sdk sdk -resource-dir build/swift/lib/swift`
objects     their code -> build/swift/obj/<Name>/*.o (Mach-O, arm64), and build/swift/symbols/<Name>.txt: what each defines
The sources are those that the Swift project had of Apple's overlays (overlays/fetch.py), with the changes in PATCHES, and ours in
overlays/<Name>/*.swift for what came later. Needs the Swift toolchain for Linux of swift.org, $APKSIM_SWIFT_TOOLCHAIN (its `usr`), and
the module of the Swift core library, $APKSIM_SWIFT_CORE (a folder with Swift.swiftmodule). When that folder has _Concurrency,
Foundation or Combine too, they are used, and what the overlays add for them is compiled; else there are stand-ins for the first two.
"""
import hashlib
import os
import pathlib
import re
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent
OUT = pathlib.Path(os.environ.get("APKSIM_IOS_BUILD", ROOT / "build")) / "swift"
TOOLCHAIN = pathlib.Path(os.environ.get("APKSIM_SWIFT_TOOLCHAIN", "/usr"))
CORE = pathlib.Path(os.environ.get("APKSIM_SWIFT_CORE", OUT / "core"))
SRC, RES, GEN = OUT / "src", OUT / "lib" / "swift", OUT / "gen"
TARGET = "arm64-apple-ios15.0"
LLVM = "/usr/lib/llvm-18/bin/"
sys.path.insert(0, str(HERE))
import fetch  # noqa: E402
import modules as config  # noqa: E402


def run(cmd, what):
    r = subprocess.run([str(c) for c in cmd], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if r.returncode:
        crash = "Stack dump" in r.stdout
        said = [s for s in r.stdout.splitlines() if not crash or "error:" in s or re.match(r"\d+\.", s)]
        sys.exit(f"overlays/build.py: {what} failed\n" + "\n".join(said[:int(os.environ.get('LINES_MAX', 60))]))
    return r.stdout


def resources():
    """The resource directory, but for the modules of the overlays: clang's headers, the shims, API notes, the core library."""
    lib = TOOLCHAIN / "lib" / "swift"
    if not (TOOLCHAIN / "bin" / "swift-frontend").exists():
        sys.exit("overlays/build.py: set APKSIM_SWIFT_TOOLCHAIN to the `usr` folder of a Swift 6.2 toolchain for Linux")
    if not (CORE / "Swift.swiftmodule").exists():
        sys.exit("overlays/build.py: set APKSIM_SWIFT_CORE to a folder with the Swift.swiftmodule of the core library for iOS")
    module = RES / "iphoneos" / "Swift.swiftmodule" / "arm64-apple-ios.swiftmodule"
    module.parent.mkdir(parents=True, exist_ok=True)
    if not module.exists() or module.read_bytes() != (CORE / "Swift.swiftmodule").read_bytes():
        shutil.copyfile(CORE / "Swift.swiftmodule", module)
    clang = (lib / "clang").resolve()
    for name, to in (("shims", SRC / "6.2.4/stdlib/public/SwiftShims/swift/shims"), ("clang", clang)):
        if not (RES / name).is_symlink() or (RES / name).readlink() != to:
            (RES / name).unlink(missing_ok=True)
            (RES / name).symlink_to(to)
    # The notes with the Swift names of Objective-C methods: the last ones of each framework, and those that are ours.
    notes = {p.name: p for v in ("4.0", "6.2.4") for p in sorted((SRC / v / "apinotes").glob("*.apinotes"))}
    (RES / "apinotes").mkdir(exist_ok=True)
    for name, p in notes.items():
        text = p.read_text()
        for old, new in config.NOTES.get(p.stem, []):
            if old not in text:
                sys.exit(f"overlays/build.py: {name} has no `{old}` to change")
            text = text.replace(old, new)
        to = RES / "apinotes" / name
        if not to.exists() or to.read_text() != text:
            to.write_text(text)


def shims():
    """The headers for the overlays' own use, as modules, without those that the newer core library brings."""
    folder = GEN / "shims"
    folder.mkdir(parents=True, exist_ok=True)
    old = SRC / "5.4.3/stdlib/public/SwiftShims"
    text = "".join(f'module {m[1]} [system] {{ header "{m[2]}" }}\n' for m in
                   re.finditer(r'module (_Swift\w+OverlayShims) \{\s*header "(\w+\.h)"', (old / "module.modulemap").read_text()))
    if not (folder / "module.modulemap").exists() or (folder / "module.modulemap").read_text() != text:
        for h in old.glob("*.h"):
            shutil.copyfile(h, folder / h.name)
        (folder / "module.modulemap").write_text(text)
    return folder


def without(text, start, file):
    """The code without the declaration whose line begins like this: its attributes and comments, and its body in braces."""
    at = re.search(r"^[ \t]*" + re.escape(start), text, flags=re.M)
    if not at:
        sys.exit(f"overlays/build.py: {file} has no {start}")
    before = text[:at.start()].splitlines(keepends=True)
    while before and before[-1].strip().startswith(("@", "//")):
        before.pop()
    depth, end = 0, text.index("{", at.end())
    for end in range(end, len(text)):
        depth += {"{": 1, "}": -1}.get(text[end], 0)
        if not depth:
            break
    return "".join(before) + text[end + 1:].lstrip("\n")


def sources(name):
    """The files of one overlay, generated and patched, in the order in which the Swift project lists them, then ours."""
    module = config.MODULES[name]
    out = GEN / name
    out.mkdir(parents=True, exist_ok=True)
    files, code = [], []
    for spec in module.get("sources", []):
        p = SRC / spec
        text = p.read_text()
        if p.suffix == ".gyb":
            text = run([sys.executable, SRC / "6.2.4/utils/gyb.py", "--line-directive=", "-DCMAKE_SIZEOF_VOID_P=8", p], f"gyb of {p.name}")
        for old, new in config.PATCHES.get(f"{name}/{p.name}", []):
            if old not in text:
                sys.exit(f"overlays/build.py: {p.name} has nothing like this to change:\n{old}")
            text = text.replace(old, new)
        for start in config.WITHOUT.get(f"{name}/{p.name}", []):
            text = without(text, start, p.name)
        text = re.sub(r"^import (_Swift\w+OverlayShims)$", r"@_implementationOnly import \1", text, flags=re.M)  # as from 5.4 on
        to = out / p.name.removesuffix(".gyb")
        if not to.exists() or to.read_text() != text:
            to.write_text(text)
        (files if to.suffix == ".swift" else code).append(to)
    ours = sorted((HERE / name).glob("*")) if (HERE / name).is_dir() else []
    files += [p for p in ours if p.suffix == ".swift"]
    code += [p for p in ours if p.suffix in (".m", ".c")]
    return files, code


def availability():
    out = []
    for line in (SRC / "6.2.4/utils/availability-macros.def").read_text().splitlines():
        if line := line.split("#")[0].strip():
            out += ["-define-availability", line]
    return out


def flags(name):
    module = config.MODULES[name]
    out = [TOOLCHAIN / "bin" / "swift-frontend", "-frontend", "-target", TARGET, "-enable-objc-interop", "-sdk", ROOT / "sdk",
           "-resource-dir", RES, "-module-cache-path", OUT / "cache", "-diagnostic-style", "llvm", "-module-name", name,
           "-module-link-name", module.get("link", f"swift{name}"),
           "-swift-version", "5", "-O", "-wmo", "-enable-library-evolution", "-autolink-force-load",
           "-disable-objc-attr-requires-foundation-module", "-plugin-path", TOOLCHAIN / "lib/swift/host/plugins",
           "-I", shims(), *availability(),
           "-disable-implicit-string-processing-module-import", "-suppress-warnings", *features()]
    if not module.get("concurrency"):
        out += ["-disable-implicit-concurrency-module-import"]
    if "include" in module:
        out += ["-I", SRC / module["include"]]
    return out + module.get("flags", [])


def key(cmd, files):
    h = hashlib.sha256(repr([str(c) for c in cmd]).encode())
    headers = [p for p in (ROOT / "sdk" / "include").rglob("*") if p.is_file()] + [p for p in (RES / "apinotes").iterdir()]
    for p in [*files, *sorted(headers)]:
        h.update(p.read_bytes())
    return h.hexdigest()


def given(name):
    """The file of a module that comes with the core library, which then takes the place of the stand-in here."""
    for p in (CORE / f"{name}.swiftmodule", CORE / f"{name}.swiftmodule" / "arm64-apple-ios.swiftmodule"):
        if p.is_file():
            return p


def features():
    """What is compiled only with the libraries that are not here: AttributedString of Foundation, and Combine."""
    return [*(["-DAPKSIM_ATTRIBUTED_STRING"] if given("Foundation") else []), *(["-DAPKSIM_COMBINE"] if given("Combine") else [])]


def build(name, objects, quiet=False):
    if p := given(name):
        to = RES / "iphoneos" / f"{name}.swiftmodule" / "arm64-apple-ios.swiftmodule"
        to.parent.mkdir(parents=True, exist_ok=True)
        if not to.exists() or to.read_bytes() != p.read_bytes():
            shutil.copyfile(p, to)
        return quiet or print(f"{name}: from the core library's folder")
    objects = objects and not config.MODULES[name].get("module only")
    files, code = sources(name)
    base = flags(name)
    module = RES / "iphoneos" / f"{name}.swiftmodule" / "arm64-apple-ios.swiftmodule"
    module.parent.mkdir(parents=True, exist_ok=True)
    obj = OUT / "obj" / name / f"{name}.o"
    cmd = [*base, "-c", "-o", obj] if objects else [*base, "-emit-module"]
    mark, want = OUT / "keys" / (name + (".o" if objects else "")), key(cmd, files + code)
    if mark.exists() and mark.read_text() == want and module.exists():
        return quiet or print(f"{name}: up to date")
    obj.parent.mkdir(parents=True, exist_ok=True)
    mark.parent.mkdir(exist_ok=True)
    run([*cmd, "-emit-module-path", module, *files], f"{name}")
    if objects:
        folders = [x for d in sorted({(SRC / s).parent for s in config.MODULES[name].get("sources", [])}) for x in ("-I", d)]
        for p in code:
            run([LLVM + "clang", "-target", TARGET, "-O2", "-fblocks", "-fobjc-arc", "-isysroot", ROOT / "sdk", "-isystem", ROOT / "sdk/include",
                 "-I", shims(), *folders, "-c", p, "-o", obj.parent / f"{p.name}.o"], p.name)
        listed = run([LLVM + "llvm-nm", "--defined-only", "--extern-only", "-j", *sorted(obj.parent.glob("*.o"))], "llvm-nm")
        (OUT / "symbols").mkdir(exist_ok=True)
        (OUT / "symbols" / f"{name}.txt").write_text("\n".join(sorted({s for s in listed.splitlines() if s.startswith("_")})) + "\n")
    mark.write_text(want)
    print(f"built {name}" + (f" ({obj.stat().st_size >> 10} kB)" if objects else ""))


def prepare():
    fetch.fetch(SRC)
    resources()
    for name in ("Combine",):  # which no overlay here is made for, but which some use
        if given(name):
            build(name, False, quiet=True)


def main():
    args = sys.argv[1:]
    names = [a for a in args if a not in ("modules", "objects")] or list(config.MODULES)
    for n in names:
        if n not in config.MODULES:
            sys.exit(f"overlays/build.py: no module {n}\n{__doc__}")
    prepare()
    for n in names:
        build(n, "objects" in args)


if __name__ == "__main__":
    main()
