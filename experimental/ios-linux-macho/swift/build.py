#!/usr/bin/env python3
"""Builds the Swift standard libraries for arm64 iOS from the open-source release, with Apple's ABI.

  swift/build.py [LIBRARY...]      default: all, in the order of LIBRARIES below

Into build/swift/: lib/libswiftCore.dylib and the others, which the runner loads in place of iOS's /usr/lib/swift, and
modules/*.swiftmodule, which Swift code is compiled against. swift/fetch.py gets the compiler and the sources, or takes
them from $APKSIM_SWIFT_HOME. Each step is run again only when something it reads has changed. swift/check_abi.py
compares the exports with the lists of Apple's libraries that the Swift project keeps.
JOBS limits what runs at once; the compiler itself uses one core for each module here.
"""
import hashlib
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
TOP = HERE.parent


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


b = load(TOP / "build.py", "runner_build")
fetch = load(HERE / "fetch.py", "swift_fetch")
OUT = b.OUT / "swift"
LIB, MODULES, GEN = OUT / "lib", OUT / "modules", OUT / "gen"
MIN_IOS = "15.0"
TARGET = f"arm64-apple-ios{MIN_IOS}"

# What the CMake files of the release define for a build of iOS's libraries (stdlib/cmake, Runtimes/Core).
DEFINES = ["SWIFT_RUNTIME", "SWIFT_OBJC_INTEROP=1", "SWIFT_LIBRARY_EVOLUTION=1", "SWIFT_ENABLE_REFLECTION", "SWIFT_THREADING_DARWIN",
           "SWIFT_STDLIB_HAS_STDIN", "SWIFT_STDLIB_HAS_ENVIRON", "SWIFT_STDLIB_HAS_DLADDR", "SWIFT_STDLIB_HAS_DLSYM=1",
           "SWIFT_STDLIB_HAS_LOCALE", "SWIFT_STDLIB_HAS_FILESYSTEM", "SWIFT_STDLIB_HAS_TYPE_PRINTING", "SWIFT_STDLIB_HAS_DARWIN_LIBMALLOC=1",
           "SWIFT_STDLIB_ENABLE_UNICODE_DATA", "SWIFT_STDLIB_ENABLE_VECTOR_TYPES", "SWIFT_STDLIB_SHORT_MANGLING_LOOKUPS",
           "SWIFT_STDLIB_OVERRIDABLE_RETAIN_RELEASE", "SWIFT_STDLIB_SUPPORT_BACK_DEPLOYMENT", "SWIFT_STDLIB_CONCURRENCY_TRACING=0",
           "SWIFT_RUNTIME_OS_VERSIONING", "SWIFT_SUPPORT_OLD_MANGLING", "SWIFT_INLINE_NAMESPACE=__runtime",
           "SWIFT_CONCURRENCY_ENABLE_DISPATCH=1", "SWIFT_CONCURRENCY_USES_DISPATCH=1", 'SWIFT_ARCH="arm64"', 'SWIFT_LIB_SUBDIR="iphoneos"',
           "LLVM_DISABLE_ABI_BREAKING_CHECKS_ENFORCING=1", "__STDC_WANT_LIB_EXT1__=1", "NDEBUG"]
SWIFT_DEFINES = ["SWIFT_ENABLE_REFLECTION", "SWIFT_RUNTIME_OS_VERSIONING", "SWIFT_STDLIB_HAS_COMMANDLINE", "SWIFT_STDLIB_HAS_STDIN",
                 "SWIFT_STDLIB_HAS_ENVIRON", "SWIFT_STDLIB_ENABLE_VECTOR_TYPES", "SWIFT_STDLIB_ENABLE_UNICODE_DATA",
                 "SWIFT_STDLIB_OVERRIDABLE_RETAIN_RELEASE", "SWIFT_ENABLE_EXPERIMENTAL_CONCURRENCY", "SWIFT_ENABLE_EXPERIMENTAL_OBSERVATION",
                 "SWIFT_ENABLE_EXPERIMENTAL_STRING_PROCESSING", "SWIFT_ENABLE_SYNCHRONIZATION", "SWIFT_CONCURRENCY_USES_DISPATCH",
                 "SWIFT_CONCURRENCY_ENABLE_DISPATCH", "SWIFT_THREADING_DARWIN"]
# SWIFT_STANDARD_LIBRARY_SWIFT_FLAGS (StdlibOptions.cmake)
FEATURES = ["NoncopyableGenerics2", "SuppressedAssociatedTypes", "SE427NoInferenceOnExtension", "NonescapableTypes", "LifetimeDependence",
            "InoutLifetimeDependence", "LifetimeDependenceMutableAccessors", "Lifetimes", "MemberImportVisibility", "TypedThrows", "Macros",
            "FreestandingMacros", "BitwiseCopyable", "Extern", "AllowUnsafeAttribute", "ValueGenerics", "AddressableParameters",
            "AddressableTypes"]

# What has to differ from the release here: (file, text, replacement). The compiler sees the changed copies (vfs.yaml).
PATCHES = [
    # Linux hands out addresses of 48 bits. The mask of iOS keeps 36.
    ("stdlib/public/runtime/Private.h", "#      define SWIFT_ISA_MASK 0x0000000ffffffff8ULL", "#      define SWIFT_ISA_MASK 0xfffffffffffffff8ULL"),
    # A box for a Swift value is an NSObject, whose memory has the runner's reference count before it.
    ("stdlib/public/runtime/SwiftValue.mm", """  void *instanceMemory = swift_slowAlloc(totalSize, alignMask);
  __SwiftValue *instance
    = objc_constructInstance(getSwiftValueClass(), instanceMemory);
""", """  __SwiftValue *instance = apx_object_create(getSwiftValueClass(), totalSize, alignMask + 1);
"""),
    ("stdlib/public/runtime/SwiftValue.mm", """  objc_destructInstance(self);
  auto totalSize = getSwiftValuePayloadOffset(alignMask) +
                   instanceType->getValueWitnesses()->size;
  swift_slowDealloc(self, totalSize, alignMask);
""", """  object_dispose(self);
"""),
    # Here a unit of mach time and of dispatch_time_t is a nanosecond (mach_timebase_info says so).
    ("stdlib/public/Concurrency/DispatchGlobalExecutor.cpp", "#define TIME_UNIT_USES_NANOSECONDS 0", "#define TIME_UNIT_USES_NANOSECONDS 1"),
]


def digest(*parts):
    h = hashlib.sha256()
    for p in parts:
        h.update((p if isinstance(p, bytes) else str(p).encode()) + b"\0")
    return h.hexdigest()


def files_key(paths):
    return digest(*[x for p in sorted(paths) for x in (p.name, p.read_bytes())])


class Build:
    def __init__(self):
        where = fetch.fetch(OUT / "from")
        self.tools, self.src, self.regex = where["toolchain"] / "usr", where["swift-src"], where["string-processing"]
        self.public = self.src / "stdlib" / "public"
        self.shims = self.public / "SwiftShims"
        b.load(b.CXX / "fetch.py").fetch(b.CXX_SRC)
        for d in (LIB, MODULES, GEN, OUT / "keys"):
            d.mkdir(parents=True, exist_ok=True)
        # What every step reads besides its sources: the release (by its version), the SDK's C headers and these scripts.
        c = [p for p in b.SDK.rglob("*") if p.is_file() and (p.suffix in (".h", ".modulemap", ".apinotes"))]
        self.base = digest(fetch.TAG, files_key(p for p in c if not p.relative_to(b.SDK).parts[0][0].isupper()))
        self.objc = digest(self.base, files_key(c))
        self.cxx = digest(self.base, files_key([*b.CXX.rglob("*.h"), *(b.CXX / "config").iterdir(), *(HERE / "include").rglob("*.h")]))
        self.generate()

    # ---- Generated sources ----
    def generate(self):
        conf = GEN / "include" / "swift" / "Runtime" / "CMakeConfig.h"
        major, minor = fetch.VERSION.split(".")[:2]
        self.write(conf, "#pragma once\n#define SWIFT_BNI_OS_BUILD 0\n#define SWIFT_BNI_XCODE_BUILD 0\n"
                         f'#define SWIFT_VERSION_MAJOR "{major}"\n#define SWIFT_VERSION_MINOR "{minor}"\n')

        changed = {}
        for name, old, new in PATCHES:
            text = changed.get(name) or (self.src / name).read_text()
            if text.count(old) != 1:
                sys.exit(f"swift/build.py: {name} is not as expected: {old!r} is there {text.count(old)} times")
            changed[name] = text.replace(old, new)
        roots = [{"name": str(self.src / n), "type": "file", "external-contents": str(self.write(GEN / "patched" / n, t))} for n, t in changed.items()]
        self.vfs = self.write(GEN / "vfs.yaml", json.dumps({"version": 0, "use-external-names": False, "roots": roots}))
        self.cxx = digest(self.cxx, repr(PATCHES))

    def write(self, path, text):
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists() or path.read_text() != text:
            path.write_text(text)
        return path

    def gyb(self, template):
        """Runs the release's own template tool."""
        out = GEN / template.name.removesuffix(".gyb")
        if not self.fresh("gyb-" + out.name, digest(fetch.TAG, template.read_bytes()), out):
            self.run(sys.executable, "-B", self.src / "utils" / "gyb.py", "-DCMAKE_SIZEOF_VOID_P=8", "--line-directive=", "-o", out, template)
            self.done("gyb-" + out.name, digest(fetch.TAG, template.read_bytes()))
        return out

    # ---- Steps ----
    def run(self, *cmd, show=False):
        r = subprocess.run([str(c) for c in cmd], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if r.returncode:
            errors = [i for i, line in enumerate(r.stdout.splitlines()) if "error" in line]
            lines = r.stdout.splitlines()
            keep = [lines[i] for e in errors[:40] for i in range(e, min(e + 4, len(lines)))] or lines[-60:]
            sys.exit("swift/build.py: failed: " + " ".join(str(c) for c in cmd[:3]) + " ...\n" + "\n".join(keep))
        if show and r.stdout.strip():
            print(r.stdout, file=sys.stderr)

    def fresh(self, step, key, *outputs):
        mark = OUT / "keys" / step
        return mark.exists() and mark.read_text() == key and all(o.exists() for o in outputs)

    def done(self, step, key):
        (OUT / "keys" / step).write_text(key)

    def c_flags(self, name):
        inc = [HERE / "include", GEN / "include", self.src / "include", self.src / "stdlib" / "include", self.shims, self.public]
        return ["-target", TARGET, "-O2", "-g0", "-fblocks", "-isysroot", b.SDK.parent, "-isystem", b.SDK, "-w", "-fvisibility=hidden",
                "-ivfsoverlay", self.vfs,
                *[f"-D{d}" for d in DEFINES], f"-D{name}_EXPORTS", f"-DSWIFT_TARGET_LIBRARY_NAME={'swiftRuntimeCore' if name == 'swiftCore' else name}",
                *[x for i in inc for x in ("-I", i)]]

    def native(self, name, sources, extra=()):
        """The C, C++ and Objective-C part of a library."""
        cxx = ["-std=c++17", "-fno-rtti", "-fno-exceptions", "-funwind-tables", "-fvisibility-inlines-hidden"]

        def flags(src):
            c = src.suffix in (".c", ".m")
            out = [self.tools / "bin" / "clang", *([] if c else [*b.cxx_flags("c++17"), *cxx]), *self.c_flags(name), *extra]
            return out + (["-fobjc-arc"] if "ARC" in src.name else [])
        any_objc = any(s.suffix in (".m", ".mm") for s in sources)
        return b.compile_all(sources, OUT / "obj" / name, flags, self.cxx + (self.objc if any_objc else ""))

    def swift(self, module, link_name, sources, flags=(), needs=(), evolution=True, stdlib=True):
        """One module of Swift code: its object file; its .swiftmodule goes to MODULES."""
        obj, out = OUT / "obj" / f"{module}.o", MODULES / f"{module}.swiftmodule"
        macros = (self.src / "utils" / "availability-macros.def").read_text().splitlines()
        available = [x for line in macros if (t := line.split("#")[0].strip()) for x in ("-define-availability", t)]
        # Not the driver: it wants a standard library for the target to be there first.
        cmd = [self.tools / "bin" / "swift-frontend", "-frontend", "-c", "-target", TARGET, "-O", "-wmo", "-module-name", module,
               "-module-link-name", link_name, "-swift-version", "5", "-enable-objc-interop", "-library-level", "api",
               *(["-enable-library-evolution"] if evolution else []), "-enforce-exclusivity=checked", "-suppress-warnings",
               "-disable-implicit-concurrency-module-import", "-disable-implicit-string-processing-module-import",
               "-disable-autolinking-runtime-compatibility-dynamic-replacements", "-runtime-compatibility-version", "none",
               "-disable-autolinking-runtime-compatibility-concurrency", "-enable-lexical-lifetimes=false", "-enable-ossa-modules",
               *[x for f in FEATURES for x in ("-enable-experimental-feature", f)], *available, *[x for d in SWIFT_DEFINES for x in ("-D", d)],
               "-plugin-path", self.tools / "lib/swift/host/plugins", "-sdk", b.SDK.parent, "-Isystem", b.SDK, "-module-cache-path", OUT / "cache",
               "-I", self.shims, "-I", MODULES, "-Xcc", "-fno-modules-validate-system-headers", "-Xcc", f"-D{link_name}_EXPORTS",
               "-Xcc", "-DSWIFT_STDLIB_HAS_ENVIRON", *(["-nostdimport"] if stdlib else []), *flags,
               "-emit-module-path", out, "-o", obj]
        key = digest(self.base, repr([str(c) for c in cmd]), files_key(sources), *[(MODULES / f"{n}.swiftmodule").read_bytes() for n in needs])
        if not self.fresh(module, key, obj, out):
            obj.parent.mkdir(parents=True, exist_ok=True)
            print(f"compiling {module}", flush=True)
            listed = self.write(OUT / "obj" / f"{module}.files", "\n".join(map(str, sources)) + "\n")
            self.run(*cmd, f"@{listed}")
            self.done(module, key)
        return obj

    def link(self, name, objects, needs=(), cxx=True):
        out = LIB / f"lib{name}.dylib"
        rc, text = b.run([b.tool("ld64.lld"), "-arch", "arm64", "-platform_version", "ios", MIN_IOS, "17.0", "-dylib", "-fixup_chains", "-undefined",
                          "dynamic_lookup", "-install_name", f"/usr/lib/swift/lib{name}.dylib", "-dead_strip", "--ignore-auto-link-option=-lobjc",
                          "--ignore-auto-link-option=-lc++", "-o", out, *objects,
                          *[LIB / f"lib{n}.dylib" for n in needs], *([b.OUT / "libc++.1.dylib"] if cxx else [])])
        if rc:
            sys.exit(f"swift/build.py: {name}: link failed\n{text}")
        print(f"built {out} ({out.stat().st_size >> 10} kB)")

    # ---- The libraries ----
    def listed(self, cmake, pattern):
        return re.findall(pattern, re.sub(r"#.*", "", cmake.read_text()), re.M)

    def core(self):
        cmake = self.public / "core" / "CMakeLists.txt"
        names = self.listed(cmake, r"^\s*(?:EMBEDDED|NORMAL)\s+([\w+/]+\.swift(?:\.gyb)?)\s*$")
        names += ["SIMDVector.swift", "SIMDConcreteOperations.swift.gyb", "SIMDVectorTypes.swift.gyb", "ObjectIdentifier+DebugDescription.swift"]
        folder = self.public / "core"
        # The compiler does not take these files in every order: the list's own, and what is generated after the rest.
        plain = [folder / n for n in dict.fromkeys(names) if not n.endswith(".gyb")]
        sources = plain + [self.gyb(folder / n) for n in dict.fromkeys(names) if n.endswith(".gyb")]
        swift = self.swift("Swift", "swiftCore", sources, ["-parse-stdlib", "-disable-objc-attr-requires-foundation-module",
                                                           "-enable-experimental-concise-pound-file", "-Xllvm", "-sil-inline-generics",
                                                           "-Xllvm", "-sil-partial-specialization"])
        rt, stubs, lib = self.public / "runtime", self.public / "stubs", self.src / "lib"
        cpp = [rt / n for n in self.listed(rt / "CMakeLists.txt", r"^\s+(\w+\.(?:cpp|mm))\)?\s*$")
               if n not in ("Leaks.mm", "Backtrace.cpp", "BacktraceUtils.cpp", "CrashHandlerMacOS.cpp", "CrashHandlerLinux.cpp",
                            "SwiftRT-COFF.cpp", "SwiftRT-ELF-WASM.cpp", "ThreadingError.cpp")]
        cpp = list(dict.fromkeys(cpp)) + [self.public / "CompatibilityOverride" / "CompatibilityOverride.cpp",
                                          self.public / "CommandLineSupport" / "CommandLine.cpp"]
        cpp += [stubs / n for n in dict.fromkeys(self.listed(stubs / "CMakeLists.txt", r"^\s+([\w/]+\.(?:cpp|mm|m))\)?\s*$"))]
        cpp += [self.gyb(stubs / "SwiftNativeNSXXXBase.mm.gyb")]
        cpp += [lib / "Demangling" / n for n in self.listed(lib / "Demangling" / "CMakeLists.txt", r"^\s+(\w+\.cpp)\)?\s*$")]
        cpp += [lib / "Threading" / n for n in ("Errors.cpp", "ThreadSanitizer.cpp")]
        cpp += [self.public / "LLVMSupport" / n for n in self.listed(self.public / "LLVMSupport" / "CMakeLists.txt", r"^\s+(\w+\.cpp)\s*$")]
        cpp += sorted((HERE / "support").glob("core*"))
        self.link("swiftCore", [swift, *self.native("swiftCore", cpp)])

    def concurrency(self):
        folder = self.public / "Concurrency"
        cmake = re.split(r"# Embedded Swift Concurrency library", (folder / "CMakeLists.txt").read_text())[0]
        text = re.sub(r"#.*", "", cmake)
        names = [n for n in dict.fromkeys(re.findall(r"^\s+([\w+/]+\.swift(?:\.gyb)?)\s*$", text, re.M))
                 if n not in ("PlatformExecutorNone.swift", "PlatformExecutorCooperative.swift")]
        sources = [self.gyb(folder / n) if n.endswith(".gyb") else folder / n for n in names]
        swift = self.swift("_Concurrency", "swift_Concurrency", sources,
                           ["-parse-stdlib", "-I", folder / "InternalShims", "-swift-async-frame-pointer=always", "-strict-memory-safety",
                            "-enable-experimental-feature", "IsolatedAny"], ["Swift"], stdlib=False)
        cpp = [n for n in dict.fromkeys(re.findall(r"^\s+(\w+\.cpp)\s*$", text, re.M)) if n != "CooperativeGlobalExecutor.cpp"]
        cpp = [folder / n for n in cpp] + [self.public / "CompatibilityOverride" / "CompatibilityOverride.cpp"]
        self.link("swift_Concurrency", [swift, *self.native("swift_Concurrency", cpp, ["-fswift-async-fp=always", "-I", folder])], ["swiftCore"])

    def onone(self):
        """What code that is not optimized calls: specializations of the standard library's generic functions."""
        obj = self.swift("SwiftOnoneSupport", "swiftSwiftOnoneSupport", [self.public / "SwiftOnoneSupport" / "SwiftOnoneSupport.swift"],
                         ["-parse-stdlib", "-Xllvm", "-sil-inline-generics=false", "-validate-tbd-against-ir=none", "-check-onone-completeness",
                          "-disable-access-control", "-strict-memory-safety"], ["Swift"], stdlib=False)
        self.link("swiftSwiftOnoneSupport", [obj], ["swiftCore"], cxx=False)

    def regex(self):
        parser = self.swift("_RegexParser", "swift_RegexParser", sorted((self.regex / "Sources" / "_RegexParser").rglob("*.swift")),
                            ["-enable-experimental-feature", "AllowRuntimeSymbolDeclarations"], ["Swift", "_Concurrency"], evolution=False, stdlib=False)
        self.link("swift_RegexParser", [parser], ["swiftCore", "swift_Concurrency"], cxx=False)
        folder = self.regex / "Sources"
        swift = self.swift("_StringProcessing", "swift_StringProcessing", sorted((folder / "_StringProcessing").rglob("*.swift")),
                           ["-DRESILIENT_LIBRARIES", "-I", folder / "_CUnicode" / "include"], ["Swift", "_Concurrency", "_RegexParser"], stdlib=False)
        c = self.native("swift_StringProcessing", sorted((folder / "_CUnicode").rglob("*.c")), ["-I", folder / "_CUnicode" / "include"])
        self.link("swift_StringProcessing", [swift, *c], ["swiftCore", "swift_RegexParser", "swift_Concurrency"], cxx=False)

    def synchronization(self):
        folder = self.public / "Synchronization"
        sources = [folder / "Cell.swift", *sorted((folder / "Atomics").glob("*.swift")), folder / "Mutex" / "DarwinImpl.swift",
                   folder / "Mutex" / "Mutex.swift", *[self.gyb(p) for p in sorted((folder / "Atomics").glob("*.gyb"))]]
        obj = self.swift("Synchronization", "swiftSynchronization", sources,
                         ["-enable-builtin-module", "-strict-memory-safety", "-enable-experimental-feature", "RawLayout",
                          "-enable-experimental-feature", "StaticExclusiveOnly"], ["Swift"], stdlib=False)
        self.link("swiftSynchronization", [obj], ["swiftCore"], cxx=False)

    def observation(self):
        folder = self.public / "Observation" / "Sources" / "Observation"
        obj = self.swift("Observation", "swiftObservation", sorted(folder.glob("*.swift")),
                         ["-enable-experimental-feature", "ExtensionMacros"], ["Swift", "_Concurrency"], stdlib=False)
        self.link("swiftObservation", [obj, *self.native("swiftObservation", sorted(folder.glob("*.cpp")))], ["swiftCore", "swift_Concurrency"])

    # ---- Apps (build.py) ----
    def app(self, module, sources, out, flags=()):
        """An app's Swift code as Xcode compiles it: one object file, and MODULE-Swift.h for its Objective-C code."""
        sources, bridge = sorted(sources), sorted(h for p in {s.parent for s in sources} for h in p.glob("*-Bridging-Header.h"))
        out.mkdir(parents=True, exist_ok=True)
        obj, header = out / f"{module}.swift.o", out / f"{module}-Swift.h"
        optimize = [] if any(str(f).startswith("-O") for f in flags) else ["-O"]
        cmd = [self.tools / "bin" / "swift-frontend", "-frontend", "-c", "-target", TARGET, *optimize, "-wmo", "-module-name", module,
               "-swift-version", "5", "-enable-objc-interop", "-sdk", b.SDK.parent, "-Isystem", b.SDK, "-module-cache-path", OUT / "cache", "-I", MODULES,
               "-I", self.shims, "-runtime-compatibility-version", "none", "-disable-autolinking-runtime-compatibility-dynamic-replacements",
               "-disable-autolinking-runtime-compatibility-concurrency", "-plugin-path", self.tools / "lib/swift/host/plugins",
               "-Xcc", "-fno-modules-validate-system-headers", *[x for h in bridge for x in ("-import-objc-header", h)],
               *(["-parse-as-library"] if all(s.name != "main.swift" for s in sources) else []), *flags,
               "-emit-objc-header-path", header, "-o", obj, *sources]
        have = sorted(MODULES.glob("*.swiftmodule"))
        for f in ("_Concurrency", "_StringProcessing"):
            if not (MODULES / f"{f}.swiftmodule").exists():
                cmd[2:2] = ["-disable-implicit-concurrency-module-import" if f == "_Concurrency" else "-disable-implicit-string-processing-module-import"]
        key = digest(self.objc, repr([str(c) for c in cmd]), files_key([*sources, *bridge, *have]), *[h.read_bytes() for s in sources for h in s.parent.glob("*.h")])
        if not self.fresh(f"app-{module}", key, obj, header):
            self.run(*cmd)
            self.done(f"app-{module}", key)
        return obj


LIBRARIES = ["core", "concurrency", "onone", "regex", "synchronization", "observation"]


def main():
    wanted = sys.argv[1:] or LIBRARIES
    for w in wanted:
        if w not in LIBRARIES:
            sys.exit(f"swift/build.py: no library {w}; there are: {' '.join(LIBRARIES)}")
    build = Build()
    for name in LIBRARIES:
        if name in wanted:
            getattr(build, name)()


if __name__ == "__main__":
    main()
