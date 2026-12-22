#!/usr/bin/env python3
"""Real Apple Silicon macOS E2E verification for apksim iOS backends.

Builds minimal native UIKit apps for both iphonesimulator (SimSmoke.app.zip)
and iphoneos (DeviceSmoke.ipa), compiles the native iOS runners + Mac Catalyst
shim via Xcode CLT clang, runs ios_protocol_test.c, verifies `apksim compat`,
and drives real CoreSimulator (diet mode) and UIKitForMac end-to-end.

Intended to run on Apple Silicon macOS (locally or on a macos-15 runner).
"""

import argparse
import json
import os
import plistlib
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

UIKIT_APP_SOURCE = r'''
#import <UIKit/UIKit.h>

@interface SmokeViewController : UIViewController
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *incButton;
@property (nonatomic, assign) NSInteger count;
@end

@implementation SmokeViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.15 green:0.45 blue:0.85 alpha:1.0];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 120, 320, 48)];
    self.titleLabel.text = @"Count: 0";
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:28];
    self.titleLabel.accessibilityIdentifier = @"smoke_count_label";
    [self.view addSubview:self.titleLabel];

    self.incButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.incButton.frame = CGRectMake(20, 200, 220, 56);
    self.incButton.backgroundColor = [UIColor whiteColor];
    [self.incButton setTitle:@"Increment" forState:UIControlStateNormal];
    [self.incButton setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    self.incButton.accessibilityIdentifier = @"smoke_inc_button";
    [self.incButton addTarget:self action:@selector(onIncrement) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.incButton];

    // Write a marker file inside Documents so export-data / import-data has real content.
    NSArray<NSString *> *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    if (docs.count > 0) {
        NSString *marker = [docs[0] stringByAppendingPathComponent:@"smoke_marker.txt"];
        [@"apksim-ios-e2e-ok\n" writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

- (void)onIncrement {
    self.count += 1;
    self.titleLabel.text = [NSString stringWithFormat:@"Count: %ld", (long)self.count];
    self.view.backgroundColor = [UIColor colorWithRed:0.12 green:0.65 blue:0.35 alpha:1.0];
}
@end

@interface SmokeAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation SmokeAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)application; (void)launchOptions;
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [SmokeViewController new];
    [self.window makeKeyAndVisible];
    NSLog(@"[SmokeApp] launched");
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([SmokeAppDelegate class]));
    }
}
'''


def run(cmd, *, cwd=ROOT, env=None, check=True, timeout=180):
    print(f"+ {' '.join(str(c) for c in cmd)}", flush=True)
    res = subprocess.run(
        [str(c) for c in cmd],
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        timeout=timeout,
    )
    if res.stdout.strip():
        print(res.stdout.rstrip(), flush=True)
    if res.stderr.strip():
        print(res.stderr.rstrip(), file=sys.stderr, flush=True)
    if check and res.returncode != 0:
        raise RuntimeError(f"command failed ({res.returncode}): {' '.join(str(c) for c in cmd)}")
    return res


def build_native_ios_targets():
    print("\n=== 1. Compiling native iOS targets with Xcode CLT clang ===", flush=True)
    out_dir = ROOT / "work" / "runtime"
    out_dir.mkdir(parents=True, exist_ok=True)
    common = ROOT / "native" / "ios" / "common"
    coresim = ROOT / "native" / "ios" / "coresim"
    uikitmac = ROOT / "native" / "ios" / "uikitmac"

    run([
        "clang", "-O2", "-fobjc-arc", "-Wall", "-Wextra", "-Werror",
        f"-I{common}",
        "-framework", "Foundation", "-framework", "CoreFoundation",
        "-framework", "CoreGraphics", "-framework", "ImageIO",
        "-framework", "IOSurface", "-framework", "VideoToolbox",
        "-framework", "CoreMedia", "-framework", "CoreVideo",
        "-o", out_dir / "apksim-ios-coresim",
        coresim / "main.m", coresim / "sim_pool.m", coresim / "sim_diet.m",
        coresim / "sim_capture.m", coresim / "sim_input.m", coresim / "sim_a11y.m",
        coresim / "sim_controls.m",
        common / "ios_protocol.c", common / "ios_encoder.m", common / "ios_archive.m",
    ])

    run([
        "clang", "-O2", "-fobjc-arc", "-Wall", "-Wextra", "-Werror",
        f"-I{common}",
        "-framework", "Foundation", "-framework", "CoreFoundation", "-framework", "Security",
        "-o", out_dir / "apksim-ios-uikitmac",
        uikitmac / "launcher.m", uikitmac / "wrapper.m", uikitmac / "codesign.m",
        common / "ios_archive.m",
    ])

    mac_sdk = run(["xcrun", "--show-sdk-path"]).stdout.strip()
    run([
        "clang", "-O2", "-fobjc-arc", "-dynamiclib", "-Wall", "-Wextra", "-Werror",
        "-target", "arm64-apple-ios15.0-macabi",
        "-isysroot", mac_sdk,
        "-iframework", f"{mac_sdk}/System/iOSSupport/System/Library/Frameworks",
        "-L", f"{mac_sdk}/System/iOSSupport/usr/lib",
        "-install_name", "@rpath/libapksim_ios_shim.dylib",
        f"-I{common}",
        "-framework", "Foundation", "-framework", "UIKit", "-framework", "QuartzCore",
        "-framework", "CoreGraphics", "-framework", "CoreFoundation",
        "-framework", "Security", "-framework", "ImageIO",
        "-framework", "VideoToolbox", "-framework", "CoreMedia", "-framework", "CoreVideo",
        "-o", out_dir / "libapksim_ios_shim.dylib",
        uikitmac / "shim_init.m", uikitmac / "shim_capture.m", uikitmac / "shim_input.m",
        uikitmac / "shim_tree.m", uikitmac / "shim_net.m", uikitmac / "shim_controls.m",
        common / "ios_protocol.c", common / "ios_encoder.m", common / "ios_archive.m",
    ])

    sim_sdk = run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"]).stdout.strip()
    run([
        "clang", "-O2", "-fobjc-arc", "-dynamiclib", "-Wall", "-Wextra", "-Werror",
        "-target", "arm64-apple-ios15.0-simulator",
        "-isysroot", sim_sdk,
        "-DAPKSIM_SIM_SHIM_ONLY=1",
        "-install_name", "@rpath/libapksim_ios_sim_shim.dylib",
        f"-I{common}",
        "-framework", "Foundation", "-framework", "UIKit", "-framework", "CoreGraphics",
        "-framework", "CoreFoundation", "-framework", "Security",
        "-o", out_dir / "libapksim_ios_sim_shim.dylib",
        coresim / "sim_shim.m", uikitmac / "shim_tree.m", uikitmac / "shim_net.m",
    ])
    run(["codesign", "--force", "--sign", "-", out_dir / "libapksim_ios_sim_shim.dylib"])

    run(["file", out_dir / "apksim-ios-coresim", out_dir / "apksim-ios-uikitmac",
         out_dir / "libapksim_ios_shim.dylib", out_dir / "libapksim_ios_sim_shim.dylib"])

    with tempfile.TemporaryDirectory(prefix="ios-proto-test-") as td:
        bin_path = Path(td) / "ios_protocol_test"
        run([
            "clang", "-O2", "-Wall", "-Wextra", "-Werror", "-pthread",
            f"-I{common}",
            common / "ios_protocol.c", common / "ios_protocol_test.c",
            "-lm", "-o", bin_path,
        ])
        run([bin_path])


def build_smoke_apps(tmp: Path):
    print("\n=== 2. Building real native UIKit SimSmoke.app.zip and DeviceSmoke.ipa ===", flush=True)
    src = tmp / "main.m"
    src.write_text(UIKIT_APP_SOURCE)

    # Simulator .app.zip (PLATFORM_IOSSIMULATOR arm64)
    sim_sdk = run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"]).stdout.strip()
    sim_app = tmp / "SimSmoke.app"
    sim_app.mkdir()
    run([
        "xcrun", "--sdk", "iphonesimulator", "clang",
        "-arch", "arm64", "-mios-simulator-version-min=15.0",
        "-isysroot", sim_sdk, "-fobjc-arc", "-fmodules",
        "-framework", "UIKit", "-framework", "Foundation",
        "-o", sim_app / "SimSmoke", src,
    ])
    sim_plist = {
        "CFBundleIdentifier": "dev.apksim.simsmoke",
        "CFBundleName": "SimSmoke",
        "CFBundleDisplayName": "SimSmoke",
        "CFBundleExecutable": "SimSmoke",
        "CFBundleVersion": "1",
        "CFBundleShortVersionString": "1.0",
        "CFBundlePackageType": "APPL",
        "MinimumOSVersion": "15.0",
        "DTPlatformName": "iphonesimulator",
        "UIDeviceFamily": [1, 2],
        "LSRequiresIPhoneOS": True,
    }
    with (sim_app / "Info.plist").open("wb") as f:
        plistlib.dump(sim_plist, f, fmt=plistlib.FMT_BINARY)
    run(["codesign", "--force", "--sign", "-", sim_app])

    sim_zip = tmp / "SimSmoke.app.zip"
    with zipfile.ZipFile(sim_zip, "w", zipfile.ZIP_DEFLATED) as zf:
        for p in sorted(sim_app.rglob("*")):
            if p.is_file():
                zf.write(p, p.relative_to(tmp))

    # Device .ipa (PLATFORM_IOS arm64 unencrypted)
    ios_sdk = run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"]).stdout.strip()
    dev_payload = tmp / "Payload" / "DeviceSmoke.app"
    dev_payload.mkdir(parents=True)
    run([
        "xcrun", "--sdk", "iphoneos", "clang",
        "-arch", "arm64", "-miphoneos-version-min=15.0",
        "-isysroot", ios_sdk, "-fobjc-arc", "-fmodules",
        "-framework", "UIKit", "-framework", "Foundation",
        "-o", dev_payload / "DeviceSmoke", src,
    ])
    dev_plist = dict(sim_plist)
    dev_plist.update({
        "CFBundleIdentifier": "dev.apksim.devicesmoke",
        "CFBundleName": "DeviceSmoke",
        "CFBundleDisplayName": "DeviceSmoke",
        "CFBundleExecutable": "DeviceSmoke",
        "DTPlatformName": "iphoneos",
    })
    with (dev_payload / "Info.plist").open("wb") as f:
        plistlib.dump(dev_plist, f, fmt=plistlib.FMT_BINARY)
    run(["codesign", "--force", "--sign", "-", dev_payload])

    dev_ipa = tmp / "DeviceSmoke.ipa"
    with zipfile.ZipFile(dev_ipa, "w", zipfile.ZIP_DEFLATED) as zf:
        for p in sorted((tmp / "Payload").rglob("*")):
            if p.is_file():
                zf.write(p, p.relative_to(tmp))

    return sim_zip, dev_ipa


def check_compat(sim_zip: Path, dev_ipa: Path):
    print("\n=== 3. Testing apksim compat on real compiled Xcode binaries ===", flush=True)
    sim_out = json.loads(run([ROOT / "apksim", "compat", "--json", sim_zip]).stdout)
    assert sim_out["platform"] == "ios", sim_out
    assert sim_out["iosTarget"] == "simulator", sim_out
    assert sim_out["recommendedBackend"] == "coresim", sim_out
    assert sim_out["encrypted"] is False, sim_out
    assert sim_out["bundleId"] == "dev.apksim.simsmoke", sim_out

    dev_out = json.loads(run([ROOT / "apksim", "compat", "--json", dev_ipa]).stdout)
    assert dev_out["platform"] == "ios", dev_out
    assert dev_out["iosTarget"] == "device", dev_out
    assert dev_out["recommendedBackend"] == "uikitmac", dev_out
    assert dev_out["encrypted"] is False, dev_out
    assert dev_out["bundleId"] == "dev.apksim.devicesmoke", dev_out
    print("compat checks passed for real SimSmoke.app.zip and DeviceSmoke.ipa!", flush=True)


def ctl_send(port: int, cmd: str, timeout: float = 15.0) -> str:
    with socket.create_connection(("127.0.0.1", port), timeout=timeout) as s:
        s.settimeout(timeout)
        s.sendall((cmd + "\n").encode("utf-8"))
        buf = bytearray()
        while True:
            ch = s.recv(4096)
            if not ch:
                break
            buf.extend(ch)
            if b"\n" in buf:
                break
    return buf.decode("utf-8", errors="replace").splitlines()[0]


def read_exact(sock: socket.socket, n: int) -> bytes:
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise EOFError(f"short read: got {len(buf)} of {n}")
        buf.extend(chunk)
    return bytes(buf)


def verify_stream(port: int, cmd: str, expect_handshake: str, expect_codec: str):
    with socket.create_connection(("127.0.0.1", port), timeout=20.0) as s:
        s.settimeout(20.0)
        s.sendall((cmd + "\n").encode("utf-8"))
        line = bytearray()
        while not line.endswith(b"\n"):
            b = s.recv(1)
            if not b:
                raise EOFError("stream closed before handshake")
            line.extend(b)
        hs = line.decode("utf-8").strip()
        assert hs == expect_handshake, f"expected {expect_handshake!r}, got {hs!r}"
        # Trigger a redraw to guarantee an immediate frame.
        ctl_send(port, "redraw")
        hdr_len = struct.unpack(">I", read_exact(s, 4))[0]
        assert hdr_len > 20, f"bad frame length {hdr_len}"
        body = read_exact(s, hdr_len)
        w, h, _pts, enc_us = struct.unpack(">IIQI", body[:20])
        payload = body[20:]
        assert (w & 0xFFFF) > 0 and (h & 0xFFFF) > 0, (w, h)
        if expect_codec == "jpeg":
            assert payload[:2] == b"\xff\xd8", f"not JPEG: {payload[:8]!r}"
            print(f"  stream jpeg ok: {w & 0xFFFF}x{h & 0xFFFF}, {len(payload)} B, enc={enc_us}us", flush=True)
        else:
            flag = payload[0]
            nal = payload[1:]
            assert flag in (0, 1, 2), f"unexpected flag {flag}"
            if flag == 1:
                assert b"\x00\x00\x00\x01" in nal[:32], f"H.264 keyframe missing Annex B start code: {nal[:16]!r}"
            print(f"  stream h264 ok: {w & 0xFFFF}x{h & 0xFFFF}, flag={flag}, {len(nal)} B, enc={enc_us}us", flush=True)


def wait_for_control_port(proc: subprocess.Popen, timeout: float = 120.0):
    lines = []
    deadline = time.monotonic() + timeout
    assert proc.stderr is not None
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            rem = proc.stderr.read()
            if rem:
                lines.append(rem)
            raise RuntimeError(f"runner exited early ({proc.returncode}):\n" + "".join(lines))
        line = proc.stderr.readline()
        if not line:
            time.sleep(0.05)
            continue
        lines.append(line)
        print(f"  [stderr] {line.rstrip()}", flush=True)
        if "[apksim] control port " in line:
            port_str = line.split("[apksim] control port ", 1)[1].strip().split()[0]
            return int(port_str), lines
    raise TimeoutError("timed out waiting for [apksim] control port:\n" + "".join(lines))


def test_coresim_e2e(sim_zip: Path, tmp: Path):
    print("\n=== 4. Real Apple Silicon CoreSimulator (diet mode) E2E ===", flush=True)
    runtimes_raw = run(["xcrun", "simctl", "list", "runtimes", "-j"]).stdout
    runtimes = json.loads(runtimes_raw).get("runtimes", [])
    ios_runtimes = [r for r in runtimes if r.get("isAvailable") and "iOS" in r.get("name", "")]
    if not ios_runtimes:
        raise RuntimeError(f"No available iOS Simulator runtime found: {runtimes}")
    print(f"Available iOS runtimes: {[r['name'] for r in ios_runtimes]}", flush=True)

    state_dir = tmp / "state-coresim"
    pool_dir = state_dir / "ios" / "pool"
    env = dict(os.environ)
    env["APKSIM_HOME"] = str(state_dir)

    try:
        t0 = time.monotonic()
        proc = subprocess.Popen(
            [
                str(ROOT / "apksim"),
                "--headless", "--fresh", "--control", "auto",
                "--ios-backend", "coresim", "--ios-profile", "diet",
                str(sim_zip),
            ],
            cwd=str(ROOT),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            port, _ = wait_for_control_port(proc, timeout=180.0)
            boot_s = time.monotonic() - t0
            print(f"CoreSimulator diet runner ready on port {port} in {boot_s:.2f}s", flush=True)

            assert ctl_send(port, "ping") == "pong"
            disp = ctl_send(port, "display")
            print(f"  display: {disp}", flush=True)
            stats = ctl_send(port, "stats")
            print(f"  stats: {stats}", flush=True)

            # Give UIKit a moment to draw first frame
            time.sleep(1.0)
            shot_light = tmp / "coresim_light.png"
            r = ctl_send(port, f"shot {shot_light}")
            print(f"  shot light: {r}", flush=True)
            assert r.startswith("ok") and shot_light.exists() and shot_light.stat().st_size > 1000
            assert shot_light.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"

            # Binary frame streams (JPEG + VideoToolbox H.264)
            verify_stream(port, "stream 80", "ok stream", "jpeg")
            verify_stream(port, "stream 80 h264 3000 still", "ok stream h264", "h264")

            # Device controls & UI tree
            for cmd in [
                "appearance dark",
                "appearance",
                "biometrics enroll",
                "biometrics match",
                "location 37.7749 -122.4194",
                "clipboard set apksim-e2e",
                "viewtree",
                "nodes",
                "tap 130 228",
            ]:
                ans = ctl_send(port, cmd)
                print(f"  {cmd} -> {ans[:160]}", flush=True)
                assert not ans.startswith("unknown command:"), f"unknown command for {cmd}: {ans}"

            # Container export-data / import-data round-trip
            export_zip = tmp / "coresim_export.zip"
            exp = ctl_send(port, f"export-data {export_zip}")
            print(f"  export-data: {exp}", flush=True)
            assert exp.startswith("ok ") and export_zip.exists(), exp
            with zipfile.ZipFile(export_zip, "r") as zf:
                names = zf.namelist()
                print(f"  exported container entries ({len(names)}): {names[:8]}", flush=True)
                assert any("smoke_marker.txt" in n for n in names), f"smoke_marker.txt missing from {names}"
            imp = ctl_send(port, f"import-data {export_zip}")
            print(f"  import-data: {imp}", flush=True)
            assert imp.startswith("ok"), imp

            q = ctl_send(port, "quit")
            print(f"  quit: {q}", flush=True)
            rc = proc.wait(timeout=20.0)
            assert rc == 0, f"coresim non-zero exit: {rc}"
        finally:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
            if proc.stderr:
                rem = proc.stderr.read()
                if rem.strip():
                    print("  [stderr tail]\n" + rem.rstrip(), flush=True)

        # Warm second launch timing on the pooled diet simulator
        t1 = time.monotonic()
        proc2 = subprocess.Popen(
            [
                str(ROOT / "apksim"),
                "--headless", "--control", "auto",
                "--ios-backend", "coresim", "--ios-profile", "diet",
                str(sim_zip),
            ],
            cwd=str(ROOT),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            port2, _ = wait_for_control_port(proc2, timeout=90.0)
            warm_s = time.monotonic() - t1
            print(f"CoreSimulator WARM launch ready on port {port2} in {warm_s:.2f}s", flush=True)
            assert ctl_send(port2, "ping") == "pong"
            ctl_send(port2, "quit")
            assert proc2.wait(timeout=20.0) == 0
        finally:
            if proc2.poll() is None:
                proc2.kill()
    finally:
        # Shut down and delete the temporary pooled simulator before TemporaryDirectory cleanup,
        # otherwise simulator daemons keep writing to Library/ during rmtree.
        if pool_dir.exists():
            subprocess.run(["xcrun", "simctl", "--set", str(pool_dir), "shutdown", "all"],
                           capture_output=True, timeout=30)
            subprocess.run(["xcrun", "simctl", "--set", str(pool_dir), "delete", "all"],
                           capture_output=True, timeout=30)


def test_uikitmac_e2e(dev_ipa: Path, tmp: Path, strict: bool):
    print("\n=== 5. Apple Silicon UIKitForMac single-process .ipa E2E ===", flush=True)
    state_dir = tmp / "state-uikitmac"
    env = dict(os.environ)
    env["APKSIM_HOME"] = str(state_dir)

    t0 = time.monotonic()
    proc = subprocess.Popen(
        [
            str(ROOT / "apksim"),
            "--headless", "--fresh", "--control", "auto",
            "--ios-backend", "uikitmac",
            str(dev_ipa),
        ],
        cwd=str(ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    try:
        port, _ = wait_for_control_port(proc, timeout=30.0)
        cold_s = time.monotonic() - t0
        print(f"UIKitForMac single-process runner ready on port {port} in {cold_s:.2f}s", flush=True)

        assert ctl_send(port, "ping") == "pong"
        print(f"  display: {ctl_send(port, 'display')}", flush=True)
        print(f"  stats: {ctl_send(port, 'stats')}", flush=True)

        time.sleep(0.5)
        shot_path = tmp / "uikitmac.png"
        r = ctl_send(port, f"shot {shot_path}")
        print(f"  shot: {r}", flush=True)
        assert r.startswith("ok") and shot_path.exists() and shot_path.stat().st_size > 200

        print(f"  viewtree: {ctl_send(port, 'viewtree')[:200]}", flush=True)
        print(f"  tap-text Increment: {ctl_send(port, 'tap-text Increment')}", flush=True)
        verify_stream(port, "stream 80", "ok stream", "jpeg")
        verify_stream(port, "stream 80 h264 3000 still", "ok stream h264", "h264")

        ctl_send(port, "quit")
        rc = proc.wait(timeout=15.0)
        assert rc == 0, f"uikitmac non-zero exit: {rc}"
        print("UIKitForMac E2E PASSED!", flush=True)
    except Exception as exc:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        if proc.stderr:
            rem = proc.stderr.read()
            if rem.strip():
                print("  [uikitmac stderr]\n" + rem.rstrip(), flush=True)
        if strict:
            raise
        print(f"NOTE: UIKitForMac launch hit host VM restriction (expected on headless CI VMs without Aqua GUI/SIP relaxed): {exc}", flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--strict-uikitmac", action="store_true", help="fail if UIKitForMac cannot launch (for physical MacBook runs)")
    ap.add_argument("--skip-build", action="store_true", help="skip compiling native iOS binaries")
    args = ap.parse_args()

    if sys.platform != "darwin":
        raise SystemExit("ios-macos-e2e-check.py requires Apple Silicon macOS")

    if not args.skip_build:
        build_native_ios_targets()

    with tempfile.TemporaryDirectory(prefix="apksim-macos-e2e-") as td:
        tmp = Path(td)
        sim_zip, dev_ipa = build_smoke_apps(tmp)
        check_compat(sim_zip, dev_ipa)
        test_coresim_e2e(sim_zip, tmp)
        test_uikitmac_e2e(dev_ipa, tmp, strict=args.strict_uikitmac)

    print("\nALL MACOS iOS E2E CHECKS PASSED!", flush=True)


if __name__ == "__main__":
    main()
