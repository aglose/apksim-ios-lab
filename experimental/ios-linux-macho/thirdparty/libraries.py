"""How `build.py thirdparty` compiles the libraries of fetch.py: what their podspecs say, against our SDK.

An app of thirdparty/apps/<Name>/ is built as one of apps/ (see build.py). Two more files beside Info.plist say what it takes:
LIBRARIES   names from the table below, one a line. Those with "framework" are embedded as dynamic frameworks, as CocoaPods'
            use_frameworks! and Carthage do, the others are linked in.
SOURCES     sources, a prefix header (.pch) or folders to include, as globs below build/thirdparty/src: a library's example or tests.
            A line with ! in front takes files out again.

"uses" in the table below names libraries whose headers one needs, and "resources" what comes into the app beside its code, or into the
framework that it is.
"""
import functools
import hashlib
import pathlib
import shutil

import fetch

HERE = pathlib.Path(__file__).resolve().parent
LIBRARIES = {
    "AFNetworking": {"sources": ["AFNetworking/*.m", "UIKit+AFNetworking/*.m"], "headers": ["AFNetworking/*.h", "UIKit+AFNetworking/*.h"], "framework": True},
    "SDWebImage": {"sources": ["SDWebImage/Core/*.m", "SDWebImage/Private/*.m"], "headers": ["SDWebImage/Core/*.h", "WebImage/SDWebImage.h"],
                   "private": ["SDWebImage/Private"], "framework": True},
    "Masonry": {"sources": ["Masonry/*.m"], "headers": ["Masonry/*.h"]},
    "FMDB": {"sources": ["src/fmdb/*.m", "src/extra/fts3/*.m"], "headers": ["src/fmdb/*.h", "src/extra/fts3/*.h"], "folder": "fmdb"},
    "MBProgressHUD": {"sources": ["MBProgressHUD.m"], "headers": ["MBProgressHUD.h"]},
    "CocoaLumberjack": {"sources": ["Sources/CocoaLumberjack/**/*.m"], "headers": ["Sources/CocoaLumberjack/include/CocoaLumberjack/*.h",
                                                                                    "Sources/CocoaLumberjack/Supporting Files/*.h"]},
    "XCTest": {"own": "xctest", "sources": ["*.m"], "headers": ["XCTest/*.h"]},  # ours: an app with it runs the tests of its SOURCES
    "Mantle": {"sources": ["Mantle/*.m", "Mantle/extobjc/*.m"], "headers": ["Mantle/include/*.h"], "private": ["Mantle/extobjc/include"], "framework": True},
    "IQKeyboardManager": {"sources": ["IQKeyboardManager/**/*.m"], "headers": ["IQKeyboardManager/**/*.h"], "framework": True},
    "DZNEmptyDataSet": {"sources": ["Source/*.m"], "headers": ["Source/*.h"]},
    "FDFullscreenPopGesture": {"sources": ["FDFullscreenPopGesture/*.m"], "headers": ["FDFullscreenPopGesture/*.h"]},
    "FDTemplateLayoutCell": {"sources": ["Classes/*.m"], "headers": ["Classes/*.h"], "folder": "UITableView+FDTemplateLayoutCell"},
    "MJRefresh": {"sources": ["MJRefresh/**/*.m"], "headers": ["MJRefresh/**/*.h"], "resources": ["MJRefresh/MJRefresh.bundle"]},
    "SVProgressHUD": {"sources": ["SVProgressHUD/*.m"], "headers": ["SVProgressHUD/*.h"], "resources": ["SVProgressHUD/SVProgressHUD.bundle"], "framework": True},
    "SDCycleScrollView": {"sources": ["SDCycleScrollView/Lib/**/*.m"], "headers": ["SDCycleScrollView/Lib/**/*.h"], "uses": ["SDWebImage"]},
    "FSCalendar": {"sources": ["FSCalendar/*.m"], "headers": ["FSCalendar/*.h"], "framework": True},
    "HMSegmentedControl": {"sources": ["HMSegmentedControl/*.m"], "headers": ["HMSegmentedControl/*.h"]},
    "iCarousel": {"sources": ["iCarousel/*.m"], "headers": ["iCarousel/*.h"]},
    "Toast": {"sources": ["Toast/*.m"], "headers": ["Toast/*.h"]},
    "PureLayout": {"sources": ["PureLayout/PureLayout/*.m"], "headers": ["PureLayout/PureLayout/include/*.h"]},
    "SWRevealViewController": {"sources": ["SWRevealViewController/*.m"], "headers": ["SWRevealViewController/*.h"]},
    "MMDrawerController": {"sources": ["MMDrawerController/*.m"], "headers": ["MMDrawerController/*.h"]},
    "YYKit": {"sources": ["YYKit/**/*.m"], "headers": ["YYKit/**/*.h"], "no_arc": ["NSObject+YYAddForARC.m", "NSThread+YYAdd.m"]},
    "TTTAttributedLabel": {"sources": ["TTTAttributedLabel/*.m"], "headers": ["TTTAttributedLabel/*.h"]},
    "pop": {"sources": ["pop/**/*.mm", "pop/**/*.cpp"], "headers": ["pop/POP*.h"]},
    "Lottie": {"sources": ["lottie-ios/Classes/**/*.m"], "headers": ["lottie-ios/Classes/PublicHeaders/*.h"]},
}


def lines(path):
    return [s for s in path.read_text().splitlines() if s.strip()] if path.exists() else []


@functools.cache
def module_cache(out, sdk):
    """A folder for the modules that clang makes of the SDK's and our XCTest's headers as they are now: several compilers at once that find
    outdated ones there damage them for each other."""
    h = hashlib.sha256()
    for path in sorted(p for folder in (sdk, HERE / "xctest") for p in folder.rglob("*") if p.suffix in (".h", ".modulemap")):
        h.update(f"{path} {path.stat().st_size} {path.stat().st_mtime_ns}\n".encode())
    folder = out / "thirdparty" / "modules" / h.hexdigest()[:16]
    for old in folder.parent.glob("*"):
        if old != folder:
            shutil.rmtree(old, ignore_errors=True)
    return folder


def flags(b):
    """As Xcode's defaults are for a new target."""
    return ["-fmodules", f"-fmodules-cache-path={module_cache(b.OUT, b.SDK)}"]


class Parts:
    """What build_app adds to an app: b is the module build.py."""

    def __init__(self, b, folder):
        self.b, self.src, self.names = b, b.OUT / "thirdparty" / "src", lines(folder / "LIBRARIES")
        for name in {*(n for n in self.names if "own" not in LIBRARIES[n]), *(s.lstrip("!").split("/")[0] for s in lines(folder / "SOURCES"))}:
            fetch.fetch(self.src, name)
        self.extra = [p for s in lines(folder / "SOURCES") if s[0] != "!" for p in self.glob(self.src, s)]
        self.extra = [p for p in self.extra if p not in {q for s in lines(folder / "SOURCES") if s[0] == "!" for q in self.glob(self.src, s[1:])}]
        self.sources = [p for p in self.extra if p.suffix in (".m", ".mm", ".c")]
        self.pch = [p for p in self.extra if p.suffix == ".pch"]
        self.headers = [p for d in {p if p.is_dir() else p.parent for p in self.extra} for p in d.glob("*.h")]
        self.flags = [*flags(b), *(x for n in self.names for x in ("-I", self.public(n).parent, "-I", self.public(n))), "-Wno-everything"]
        self.flags += [f"-fmodule-map-file={self.root(n) / 'module.modulemap'}" for n in self.names if "own" in LIBRARIES[n]]
        self.flags += [x for d in sorted({p.parent for p in self.headers}) for x in ("-I", d)]
        self.headers += [h for n in self.names if "own" in LIBRARIES[n] for h in self.root(n).rglob("*.h")]  # compile again when these change

        self.cxx = any(p.suffix in (".mm", ".cpp") for n in self.names for g in LIBRARIES[n]["sources"] for p in self.glob(self.root(n), g))

    def root(self, name):
        own = LIBRARIES[name].get("own")
        return HERE / own if own else self.src / name

    @staticmethod
    def glob(root, pattern):
        found = sorted(root.glob(pattern))
        if not found and root.is_dir() and (root / pattern.split("/")[0]).is_dir():
            raise SystemExit(f"thirdparty: nothing matches {pattern} below {root}")
        return found

    def public(self, name):
        """The folder that makes #import <Library/Header.h> work, which CocoaPods makes too."""
        lib = LIBRARIES[name]
        to = self.b.OUT / "thirdparty" / "headers" / name / lib.get("folder", name)
        want = {h.name: h for g in lib["headers"] for h in self.glob(self.root(name), g)}
        if {p.name: p.resolve() for p in to.glob("*")} != {n: h.resolve() for n, h in want.items()}:
            shutil.rmtree(to, ignore_errors=True)
            to.mkdir(parents=True)
            for n, h in want.items():
                (to / n).symlink_to(h.resolve())  # not a copy: #import tells files apart, not contents
        return to

    def resources(self, name):
        """Files and bundles that belong beside the code."""
        return [p for g in LIBRARIES[name].get("resources", []) for p in self.glob(self.root(name), g)]

    def libraries(self):
        """[(name, objects, as a framework)], compiled."""
        out = []
        for name in self.names:
            lib, root, public = LIBRARIES[name], self.root(name), self.public(name)
            srcs = [p for g in lib["sources"] for p in self.glob(root, g)]
            own = [x for d in [public, *(root / p for p in lib.get("private", [])), *sorted({s.parent for s in srcs})] for x in ("-I", d)]
            own += [x for n in lib.get("uses", []) for d in (self.public(n).parent, self.public(n)) for x in ("-I", d)]
            key = self.b.stamp([*self.b.SDK.rglob("*.h"), *root.rglob("*.h")])
            pch = ["-include", "UIKit/UIKit.h"]  # what the prefix header holds that CocoaPods writes for each library

            def cc(src):
                cxx = src.suffix in (".mm", ".cpp")  # without modules, as Xcode compiles them
                return [self.b.tool("clang"), *(self.b.cxx_flags("c++11") if cxx else []), *self.b.MACHO, "-Wno-everything", "-Werror=objc-method-access",
                        "-Werror=implicit-function-declaration", "-fno-objc-arc" if src.name in lib.get("no_arc", []) else "-fobjc-arc",
                        *([] if cxx else flags(self.b)), *(pch if src.suffix == ".m" else []), "-I", public.parent, *own]
            objs = self.b.compile_all(srcs, self.b.OUT / "thirdparty" / "obj" / name, cc, key)
            out.append((name, objs, lib.get("framework", False)))
        return out
