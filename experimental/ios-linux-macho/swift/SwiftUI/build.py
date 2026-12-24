#!/usr/bin/env python3
"""Builds SwiftUI, ours (DESIGN.md): the last part of swift/build.py, whose libraries and overlays have to be there.

  swift/SwiftUI/build.py [check]      check: only type-checks, in a fifth of the time

Into build/swift/: lib/SwiftUI.dylib, which the runner loads for SwiftUI.framework and SwiftUICore.framework; client/SwiftUI.swiftmodule,
what apps are compiled against; and frameworks/SwiftUI.framework and lib/libSwiftUI.tbd to link them with.
From the same sources two module files are made. The library's own knows the requirements of ours (`_apxNode` and the like), the one for
apps does not (APX_CLIENT), since Xcode's module does not have them either: a conformance in an app then has a hole there, which the
runtime fills with our default. An app compiled against the first would hide that, so `check_app` fails for an object that names one.
"""
import importlib.util
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
OURS = re.compile(r"_apx(Node|Attach|Fill|Part|Gesture|Root)\b|_apx(Node|Attach|Fill|Part|Gesture|Root)_")
PATH = "/System/Library/Frameworks/SwiftUI.framework/SwiftUI"


def sources():
    return sorted(HERE.glob("*/*.swift"))


def command(build, b, client):
    """What compiles the module, but for its outputs and files."""
    return [build.tools / "bin" / "swift-frontend", "-frontend", "-target", b.TARGET, "-O", "-wmo", "-parse-as-library", "-module-name", "SwiftUI",
            "-swift-version", "5", "-enable-objc-interop", "-enable-library-evolution", "-module-link-name", "SwiftUI", "-suppress-warnings",
            "-runtime-compatibility-version", "none", "-disable-autolinking-runtime-compatibility-dynamic-replacements",
            "-disable-autolinking-runtime-compatibility-concurrency", "-disable-availability-checking", "-disable-implicit-string-processing-module-import",
            "-no-serialize-debugging-options", "-Xcc", "-fmodules-validate-system-headers", *build.where(), "-I", b.MODULES, "-I", build.shims,
            *(["-DAPX_CLIENT", "-experimental-skip-non-inlinable-function-bodies-without-types"] if client else [])]


def library(build):
    b, files = sys.modules[type(build).__module__], sources()
    folder, client = b.OUT / "obj" / "SwiftUI", b.OUT / "client"
    folder.mkdir(parents=True, exist_ok=True)
    client.mkdir(exist_ok=True)
    obj, module, theirs, lib = folder / "SwiftUI.o", folder / "SwiftUI.swiftmodule", client / "SwiftUI.swiftmodule", b.LIB / "SwiftUI.dylib"
    for step, cmd, made in (("SwiftUI", [*command(build, b, False), "-c", "-emit-module-path", module, "-o", obj, *files], [obj, module]),
                            ("SwiftUI-client", [*command(build, b, True), "-emit-module", "-o", theirs, *files], [theirs])):
        rules, key = folder / f"{step}.d", b.digest(b.fetch.TAG, *cmd)
        if not build.fresh(step, key, *made):
            print(f"compiling {step}", flush=True)
            build.run(*cmd, "-track-system-dependencies", "-emit-dependencies-path", rules)
            build.done(step, key, rules, made)
    link(build, b, obj, lib)
    names = {n for n in b.b.nm(lib, "--defined-only", "--extern-only")}
    build.stub("SwiftUI", names)
    checks = [HERE.parent / n for n in ("check_swiftui.py", "surface.py", "swiftui-names.txt", "swiftui-missing.txt")]
    if not build.fresh("check-SwiftUI", "1"):
        build.run(sys.executable, "-B", checks[0], show=True)
        build.done("check-SwiftUI", "1", [lib, *checks])
    build.write(b.LIB / "libSwiftUI.tbd", (b.STUBS / "SwiftUI.framework" / "SwiftUI.tbd").read_text())


def link(build, b, obj, lib):
    cmd = [b.b.tool("ld64.lld"), "-arch", "arm64", "-platform_version", "ios", b.MIN_IOS, "17.0", "-dylib", "-fixup_chains", "-undefined", "dynamic_lookup",
           "-install_name", PATH, "-dead_strip", "--ignore-auto-link-option=-lobjc", "--ignore-auto-link-option=-lSwiftUI", "-L", b.LIB, "-o", lib, obj]
    key = b.digest(*cmd)
    if not build.fresh("link-SwiftUI", key, lib):
        build.run(*cmd)
        build.done("link-SwiftUI", key, [obj, *b.LIB.glob("libswift*.dylib")], [lib])
        print(f"built {lib} ({lib.stat().st_size >> 10} kB)")


def check_app(b, obj):
    """An app's object that names a requirement of ours was compiled against the wrong module."""
    if ours := [n for n in b.b.nm(obj, "--undefined-only") if "SwiftUI" in n and OURS.search(n)]:
        sys.exit(f"swift/build.py: {obj.name} names what no app built by Xcode can: {' '.join(ours[:5])}")


def main():
    spec = importlib.util.spec_from_file_location("swift_build", HERE.parent / "build.py")
    b = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = b
    spec.loader.exec_module(b)
    build = b.Build()
    if sys.argv[1:] == ["check"]:
        build.run(*command(build, b, False), "-typecheck", *sources())
    else:
        library(build)


if __name__ == "__main__":
    main()
