#!/usr/bin/env python3
"""Methods of public classes that an app could replace without knowing: `tests/private.py` after `build.py frameworks`.

An app's subclass or category with the same selector as a private method of ours takes its place (UISegmentedControl once called an
app's -layoutSegments for its own). So a method that no header of the SDK declares has to have `apx` in its name: `_apxLayOut`, or
`_initApx...`, which ARC takes for an initializer.
"""
import os
import pathlib
import re
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent.parent
OUT = pathlib.Path(os.environ.get("APKSIM_IOS_BUILD", HERE / "build"))
LLVM = "/usr/lib/llvm-18/bin/"
SDK = HERE / "sdk" / "include"
# Called by the Objective-C runtime or by compiled code, or Apple's own names that frameworks and old nibs send.
KNOWN = {".cxx_construct", ".cxx_destruct", "_isDeallocating", "_tryRetain", "allowsWeakReference", "retainWeakReference", "forward::", "_cfTypeID",
         "attributedMessage", "setAttributedMessage:", "contentViewController", "setContentViewController:", "titleTextColor", "setTitleTextColor:",
         "setAccessoryActionSegueTemplate:", "setAccessoryActionSegueTemplateStorage:", "setSelectionSegueTemplate:", "encodedConstant", "setEncodedConstant:"}


def main():
    names = re.findall(r"^module (\w+) \[system\] \{ umbrella", (SDK / "module.modulemap").read_text(), re.M)
    source = "".join(f"#import <{n}/{n}.h>\n" for n in names) + "#import <UIKit/UIGestureRecognizerSubclass.h>\n#import <objc/runtime.h>\n"
    r = subprocess.run([LLVM + "clang", "-target", "arm64-apple-ios15.0", "-fblocks", "-w", "-isysroot", SDK.parent, "-isystem", SDK, "-x",
                        "objective-c", "-fsyntax-only", "-fno-color-diagnostics", "-Xclang", "-ast-dump", "-"],
                       input=source, capture_output=True, text=True)
    if r.returncode:
        sys.exit("tests/private.py: the SDK's headers do not compile together:\n" + r.stderr[-3000:])
    public, declared = set(), set()
    for line in r.stdout.splitlines():
        if "ObjCMethodDecl" in line:
            m = re.search(r" (?:implicit )?[-+] (\S+) '", line)
            if m:
                declared.add(m[1])
        elif "ObjCPropertyDecl" in line:  # its setter too, which the kit has where the headers say readonly
            m = re.search(r" (\w+) '", line)
            if m:
                declared.add(f"set{m[1][0].upper()}{m[1][1:]}:")
        elif "ObjCInterfaceDecl" in line:
            public.add(line.split()[-1])
    kit = subprocess.run([LLVM + "llvm-nm", "--defined-only", "-j", *(OUT / "frameworks").rglob("*.o")], capture_output=True, text=True, check=True)
    bad = set()
    for m in re.finditer(r"^([-+])\[(\w+)(?:\(\w*\))? (\S+)\]$", kit.stdout, re.M):
        if m[2] in public and m[3] not in declared and m[3] not in KNOWN and not re.match(r"_?(set_?|init(With)?)?[aA]px", m[3]):
            bad.add(f"{m[1]}[{m[2]} {m[3]}]")
    print(f"{len(public)} public classes, {len(declared)} selectors in the headers, {len(bad)} private methods without `_apx`")
    print("".join(f"  {b}\n" for b in sorted(bad)), end="")
    return bool(bad)


if __name__ == "__main__":
    sys.exit(main())
