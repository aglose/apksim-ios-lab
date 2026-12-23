#!/usr/bin/env python3
"""Builds the Swift fixture apps with Xcode, on a Mac: `build.py [--targets 15.0 17.0] [--out DIR] [NAME...]`

Each app is built for the device (arm64) in Release, optimized and stripped as an archive is, without a signature, once for every
deployment target that it can have, and packed as DIR/NAME-ios15.ipa. An app that does not compile does not stop the others; the
exit status is 1 then. The Xcode project is written anew each time (`--project-only` ends there, on any system).

Nothing of Apple's may be in the packages: one with a library beside the app (Xcode puts Swift's into apps for older systems) is
refused.
"""
import argparse
import hashlib
import json
import pathlib
import plistlib
import shutil
import subprocess
import sys
import zipfile

HERE = pathlib.Path(__file__).resolve().parent
# The first iOS that has what the app uses.
APPS = {"HelloSwift": 15, "HelloUI": 15, "SwiftCheck": 15, "Counter": 15, "Feed": 15, "Classic": 15, "Quotes": 15, "Ledger": 15,
        "Todo": 17, "Layouts": 17, "Notebook": 17}


def project(folder):
    """An Xcode project with a target per app."""
    objects = {}

    def add(kind, what, /, **fields):
        key = hashlib.sha256(f"{kind} {what}".encode()).hexdigest()[:24].upper()
        objects[key] = {"isa": kind, **fields}
        return key

    def configurations(name, settings):
        c = add("XCBuildConfiguration", name, name="Release", buildSettings=settings)
        return add("XCConfigurationList", name, buildConfigurations=[c], defaultConfigurationIsVisible="0", defaultConfigurationName="Release")

    targets, products, groups = [], [], []
    for app, first in APPS.items():
        files = []
        for p in sorted((HERE / app).glob("*.swift")):
            files.append(add("PBXFileReference", f"{app}/{p.name}", lastKnownFileType="sourcecode.swift", path=str(p), sourceTree="<absolute>"))
        groups.append(add("PBXGroup", app, children=files, name=app, sourceTree="<group>"))
        product = add("PBXFileReference", f"{app}.app", explicitFileType="wrapper.application", includeInIndex="0", path=f"{app}.app",
                      sourceTree="BUILT_PRODUCTS_DIR")
        products.append(product)
        sources = add("PBXSourcesBuildPhase", app, buildActionMask="2147483647", runOnlyForDeploymentPostprocessing="0",
                      files=[add("PBXBuildFile", f, fileRef=f) for f in files])
        frameworks = add("PBXFrameworksBuildPhase", app, buildActionMask="2147483647", files=[], runOnlyForDeploymentPostprocessing="0")
        settings = {"PRODUCT_NAME": app, "PRODUCT_BUNDLE_IDENTIFIER": f"dev.apksim.fixtures.{app}", "GENERATE_INFOPLIST_FILE": "YES",
                    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES", "INFOPLIST_KEY_UISupportedInterfaceOrientations":
                    "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
                    "MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "1", "TARGETED_DEVICE_FAMILY": "1,2",
                    "IPHONEOS_DEPLOYMENT_TARGET": f"{first}.0"}
        if (HERE / app / "Info.plist").exists():
            settings["INFOPLIST_FILE"] = str(HERE / app / "Info.plist")
        targets.append(add("PBXNativeTarget", app, name=app, productName=app, productType="com.apple.product-type.application",
                           productReference=product, buildPhases=[sources, frameworks], buildRules=[], dependencies=[],
                           buildConfigurationList=configurations(app, settings)))
    products = add("PBXGroup", "Products", children=products, name="Products", sourceTree="<group>")
    root = add("PBXProject", "Fixtures", attributes={"BuildIndependentTargetsInParallel": "1"}, compatibilityVersion="Xcode 14.0",
               developmentRegion="en", hasScannedForEncodings="0", knownRegions=["en", "Base"], projectDirPath="", projectRoot="",
               mainGroup=add("PBXGroup", "main", children=[*groups, products], sourceTree="<group>"), productRefGroup=products, targets=targets,
               buildConfigurationList=configurations("project", {
                   "SDKROOT": "iphoneos", "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator", "SWIFT_VERSION": "5.0",
                   "SWIFT_OPTIMIZATION_LEVEL": "-O", "SWIFT_COMPILATION_MODE": "wholemodule", "ENABLE_NS_ASSERTIONS": "NO",
                   "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ENABLE_MODULES": "YES", "DEAD_CODE_STRIPPING": "YES",
                   "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym", "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
                   "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks"}))
    out = folder / "Fixtures.xcodeproj" / "project.pbxproj"
    out.parent.mkdir(parents=True, exist_ok=True)
    data = {"archiveVersion": "1", "classes": {}, "objectVersion": "56", "objects": objects, "rootObject": root}
    out.write_text("// !$*UTF8*$!\n" + openstep(data) + "\n")
    return out.parent


def openstep(v, depth=0):
    """The old text form of property lists, which Xcode writes its projects in."""
    tab = "\t" * (depth + 1)
    if isinstance(v, dict):
        return "{\n" + "".join(f"{tab}{json.dumps(k)} = {openstep(x, depth + 1)};\n" for k, x in v.items()) + tab[1:] + "}"
    if isinstance(v, list):
        return "(\n" + "".join(f"{tab}{openstep(x, depth + 1)},\n" for x in v) + tab[1:] + ")"
    return json.dumps(v, ensure_ascii=False)


def pack(app, ipa):
    foreign = [str(p.relative_to(app)) for p in app.rglob("*") if p.suffix in (".dylib", ".framework", ".swiftinterface", ".tbd")]
    if foreign:
        raise RuntimeError(f"{app.name} brings libraries: {', '.join(foreign)}")
    with zipfile.ZipFile(ipa, "w", zipfile.ZIP_DEFLATED) as z:
        for p in sorted(app.rglob("*")):
            if p.is_file():
                z.write(p, pathlib.Path("Payload") / app.name / p.relative_to(app))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("apps", nargs="*", metavar="NAME", help=", ".join(APPS))
    p.add_argument("--targets", nargs="+", default=["15.0", "17.0"], help="deployment targets (default: 15.0 17.0)")
    p.add_argument("--out", type=pathlib.Path, default=HERE / "build")
    p.add_argument("--project-only", action="store_true")
    a = p.parse_args()
    unknown = set(a.apps) - set(APPS)
    if unknown:
        p.error(f"no such app: {', '.join(sorted(unknown))}")
    a.out = a.out.resolve()
    a.out.mkdir(parents=True, exist_ok=True)
    xcodeproj = project(a.out / "project")
    if a.project_only:
        return print(xcodeproj)
    failed = []
    for target in a.targets:
        for name in a.apps or APPS:
            if float(target) < APPS[name]:
                continue
            label = f"{name}-ios{target.removesuffix('.0')}"
            work = a.out / "work" / label
            shutil.rmtree(work, ignore_errors=True)
            r = subprocess.run(["xcodebuild", "-project", xcodeproj, "-target", name, "-configuration", "Release", "-sdk", "iphoneos",
                                "ARCHS=arm64", f"IPHONEOS_DEPLOYMENT_TARGET={target}", f"SYMROOT={work}/products", f"OBJROOT={work}/objects",
                                "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "DEPLOYMENT_POSTPROCESSING=YES",
                                "STRIP_INSTALLED_PRODUCT=YES", "build"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            (a.out / f"{label}.log").write_text(r.stdout)
            try:
                if r.returncode:
                    lines = [x for x in dict.fromkeys(r.stdout.splitlines()) if "error:" in x] or r.stdout.splitlines()[-20:]
                    raise RuntimeError("\n  ".join(["it does not build:", *lines[:40]]))
                built = work / "products" / "Release-iphoneos" / f"{name}.app"
                info = plistlib.loads((built / "Info.plist").read_bytes())
                pack(built, a.out / f"{label}.ipa")
                print(f"{label}: {(a.out / f'{label}.ipa').stat().st_size >> 10} KB, SDK {info.get('DTSDKName')}, Xcode {info.get('DTXcode')}", flush=True)
            except (RuntimeError, OSError) as e:
                failed.append(label)
                print(f"{label}: {e}", flush=True)
    if failed:
        sys.exit(f"{len(failed)} not built: {' '.join(failed)}")


if __name__ == "__main__":
    main()
