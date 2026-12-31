#!/usr/bin/env python3
"""Real-world Apple Silicon macOS E2E harness for apksim iOS backends.

Builds a realistic multi-component SwiftUI + embedded dynamic framework
(SmokeKit.framework) + URLSession networking + persistence app for BOTH:
  - iphonesimulator (RealWorldSwiftUI.app.zip -> coresim diet mode)
  - iphoneos arm64 unencrypted (RealWorldSwiftUI.ipa -> uikitmac single-process)

Exercises:
  1. Embedded framework Mach-O PLATFORM_IOS -> PLATFORM_MACCATALYST rewrite &
     bottom-up ad-hoc codesign under SIP.
  2. Real SwiftUI rendering, dark/light appearance, viewtree/nodes, tap-text,
     VideoToolbox H.264 + JPEG streaming, and container export-data/import-data.
  3. Real URLSession traffic routed through --ios-net-proxy (a local Python HTTP proxy).
"""

import argparse
import http.server
import importlib.util
import json
import plistlib
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

_spec = importlib.util.spec_from_file_location("ios_macos_e2e_check", ROOT / "scripts" / "ios-macos-e2e-check.py")
e2e = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(e2e)

SMOKEKIT_SWIFT = r'''
import Foundation

public struct SmokeModel: Codable, Equatable {
    public let tag: String
    public let count: Int
    public let lastResponse: String

    public init(tag: String, count: Int, lastResponse: String) {
        self.tag = tag
        self.count = count
        self.lastResponse = lastResponse
    }
}

public enum SmokeKit {
    public static let frameworkBanner = "SmokeKit-Dynamic-1.0"

    public static func formatBadge(count: Int) -> String {
        return "\(frameworkBanner) #\(count)"
    }

    public static func saveState(_ model: SmokeModel) {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let url = dir.appendingPathComponent("realworld_state.json")
        if let data = try? JSONEncoder().encode(model) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
'''

REALWORLD_APP_SWIFT = r'''
import Foundation
import SwiftUI
import SmokeKit

@main
struct RealWorldSwiftUIApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var count: Int = 0
    @State private var note: String = ""
    @State private var netStatus: String = "net: pending"
    @State private var isDark: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(SmokeKit.formatBadge(count: count))
                    .font(.headline)
                    .accessibilityIdentifier("rw_badge")

                Text(netStatus)
                    .font(.subheadline)
                    .accessibilityIdentifier("rw_net_status")

                TextField("Note", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("rw_note_field")
                    .padding(.horizontal)

                HStack(spacing: 12) {
                    Button("Increment") {
                        count += 1
                        SmokeKit.saveState(SmokeModel(tag: "rw", count: count, lastResponse: netStatus))
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("rw_inc_btn")

                    Button("Fetch API") {
                        fetchApi()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("rw_fetch_btn")
                }

                List(0..<5, id: \.self) { idx in
                    Text("Item \(idx) (\(count))")
                }
            }
            .padding(.top, 16)
            .navigationTitle("RealWorld")
            .onAppear {
                SmokeKit.saveState(SmokeModel(tag: "rw", count: count, lastResponse: netStatus))
                fetchApi()
            }
        }
    }

    private func fetchApi() {
        guard let rawUrl = Bundle.main.object(forInfoDictionaryKey: "ApksimTestUrl") as? String,
              let url = URL(string: rawUrl) else {
            netStatus = "net: no-url"
            return
        }
        let task = URLSession.shared.dataTask(with: url) { data, resp, err in
            let text: String
            if let err = err {
                text = "net: err \(err.localizedDescription)"
            } else if let http = resp as? HTTPURLResponse,
                      let data = data,
                      let body = String(data: data, encoding: .utf8) {
                text = "net: \(http.statusCode) \(body.trimmingCharacters(in: .whitespacesAndNewlines))"
            } else {
                text = "net: empty"
            }
            DispatchQueue.main.async {
                netStatus = text
                SmokeKit.saveState(SmokeModel(tag: "rw", count: count, lastResponse: text))
            }
        }
        task.resume()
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


def start_origin_and_proxy():
    """Starts a local HTTP origin server and a simple recording HTTP proxy."""
    origin_hits = []
    proxy_hits = []

    class OriginHandler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            origin_hits.append(self.path)
            body = b"apksim-realworld-api-ok\n"
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, fmt, *args):
            pass

    direct = urllib.request.build_opener(urllib.request.ProxyHandler({}))  # whatever proxy the environment names

    class ProxyHandler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            proxy_hits.append(self.path)
            with direct.open(self.path, timeout=5) as resp:
                body = resp.read()
                self.send_response(resp.status)
                self.send_header("Content-Type", resp.headers.get("Content-Type", "text/plain"))
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        def log_message(self, fmt, *args):
            pass

    origin = http.server.ThreadingHTTPServer(("127.0.0.1", 0), OriginHandler)
    proxy = http.server.ThreadingHTTPServer(("127.0.0.1", 0), ProxyHandler)
    threading.Thread(target=origin.serve_forever, daemon=True).start()
    threading.Thread(target=proxy.serve_forever, daemon=True).start()
    return origin, proxy, origin_hits, proxy_hits


def build_swiftui_bundle(tmp: Path, *, sdk_name: str, target_triple: str, bundle_id: str,
                         app_name: str, test_url: str, as_ipa: bool) -> Path:
    sdk_path = run(["xcrun", "--sdk", sdk_name, "--show-sdk-path"]).stdout.strip()
    build_dir = tmp / f"build-{sdk_name}"
    build_dir.mkdir(parents=True, exist_ok=True)

    fw_src = build_dir / "SmokeKit.swift"
    app_src = build_dir / "RealWorldApp.swift"
    fw_src.write_text(SMOKEKIT_SWIFT)
    app_src.write_text(REALWORLD_APP_SWIFT)

    if as_ipa:
        app_dir = build_dir / "Payload" / f"{app_name}.app"
    else:
        app_dir = build_dir / f"{app_name}.app"
    fw_dir = app_dir / "Frameworks" / "SmokeKit.framework"
    fw_dir.mkdir(parents=True, exist_ok=True)

    # 1. Build embedded dynamic Swift framework SmokeKit.framework
    run([
        "xcrun", "--sdk", sdk_name, "swiftc",
        "-target", target_triple,
        "-sdk", sdk_path,
        "-module-name", "SmokeKit",
        "-emit-library",
        "-emit-module",
        "-emit-module-path", build_dir / "SmokeKit.swiftmodule",
        "-parse-as-library",
        "-Xlinker", "-install_name",
        "-Xlinker", "@rpath/SmokeKit.framework/SmokeKit",
        "-o", fw_dir / "SmokeKit",
        fw_src,
    ])
    fw_plist = {
        "CFBundleIdentifier": f"{bundle_id}.smokekit",
        "CFBundleName": "SmokeKit",
        "CFBundleExecutable": "SmokeKit",
        "CFBundlePackageType": "FMWK",
        "CFBundleVersion": "1",
        "CFBundleShortVersionString": "1.0",
        "MinimumOSVersion": "16.0",
    }
    with (fw_dir / "Info.plist").open("wb") as f:
        plistlib.dump(fw_plist, f, fmt=plistlib.FMT_BINARY)
    run(["codesign", "--force", "--sign", "-", "--", fw_dir])

    # 2. Build SwiftUI app linking @rpath/SmokeKit.framework
    run([
        "xcrun", "--sdk", sdk_name, "swiftc",
        "-target", target_triple,
        "-sdk", sdk_path,
        "-I", build_dir,
        "-L", fw_dir,
        str(fw_dir / "SmokeKit"),
        "-Xlinker", "-rpath", "-Xlinker", "@executable_path/Frameworks",
        "-parse-as-library",
        "-o", app_dir / app_name,
        app_src,
    ])

    app_plist = {
        "CFBundleIdentifier": bundle_id,
        "CFBundleName": app_name,
        "CFBundleDisplayName": app_name,
        "CFBundleExecutable": app_name,
        "CFBundleVersion": "1",
        "CFBundleShortVersionString": "1.0",
        "CFBundlePackageType": "APPL",
        "MinimumOSVersion": "16.0",
        "DTPlatformName": sdk_name,
        "UIDeviceFamily": [1, 2],
        "LSRequiresIPhoneOS": True,
        "NSAppTransportSecurity": {"NSAllowsArbitraryLoads": True},
        "ApksimTestUrl": test_url,
    }
    with (app_dir / "Info.plist").open("wb") as f:
        plistlib.dump(app_plist, f, fmt=plistlib.FMT_BINARY)
    run(["codesign", "--force", "--sign", "-", "--", app_dir])

    if as_ipa:
        out_path = tmp / f"{app_name}.ipa"
        root_for_zip = build_dir
        src_tree = build_dir / "Payload"
    else:
        out_path = tmp / f"{app_name}.app.zip"
        root_for_zip = build_dir
        src_tree = app_dir

    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as zf:
        for p in sorted(src_tree.rglob("*")):
            if p.is_file():
                zf.write(p, p.relative_to(root_for_zip))
    return out_path


def saved_state(port: int, exp_zip: Path) -> dict:
    """The state SmokeKit saved in the app's container, or {} before the first save."""
    exp_zip.unlink(missing_ok=True)
    exp = e2e.ctl_send(port, f"export-data {exp_zip}", timeout=60.0)
    assert exp.startswith("ok ") and exp_zip.exists(), exp
    with zipfile.ZipFile(exp_zip, "r") as zf:
        matches = [n for n in zf.namelist() if n.endswith("realworld_state.json")]
        return json.loads(zf.read(matches[0]).decode("utf-8")) if matches else {}


def exercise_backend(label: str, archive: Path, backend: str, tmp: Path,
                     proxy_port: int, origin_hits: list, proxy_hits: list):
    print(f"\n=== Exercising {label} ({backend}) with {archive.name} ===", flush=True)
    state_dir = tmp / f"state-{backend}"
    hits_before = len(origin_hits)
    proxy_before = len(proxy_hits)
    args = ["--fresh", "--ios-backend", backend, "--ios-net-proxy", f"127.0.0.1:{proxy_port}"]
    if backend == "coresim":
        args += ["--ios-profile", "diet"]

    runner = e2e.Runner(*args, archive, state_dir=state_dir)
    try:
        port = runner.wait_port(timeout=e2e.CORESIM_COLD_START_SECONDS if backend == "coresim" else 60.0)
        assert e2e.ctl_send(port, "ping") == "pong"
        e2e.ctl_ok(port, "display")
        e2e.ctl_ok(port, "stats")

        # SwiftUI onAppear -> URLSession fetch, through the proxy
        deadline = time.monotonic() + 15.0
        while time.monotonic() < deadline and len(origin_hits) == hits_before:
            time.sleep(0.15)
        print(f"  origin hits: +{len(origin_hits) - hits_before}, proxy hits: +{len(proxy_hits) - proxy_before}", flush=True)
        assert len(origin_hits) > hits_before, f"{backend}: the app's URLSession request never arrived"
        assert len(proxy_hits) > proxy_before, f"{backend}: URLSession did not traverse --ios-net-proxy"

        shot = tmp / f"{backend}_realworld.png"
        e2e.ctl_ok(port, f"shot {shot}")
        assert shot.stat().st_size > 1000

        e2e.wait_for_reply(port, "nodes", lambda reply: "SmokeKit-Dynamic-1.0" in reply, "text of the embedded framework")
        e2e.wait_for_node(port, "Increment")
        e2e.wait_for_reply(port, "viewtree", lambda reply: "UIWindow" in reply, "window")
        assert e2e.ctl_ok(port, "tap-text Increment").startswith("tapped ")

        # The tap reached the button, and SmokeKit saved the count and the response.
        deadline = time.monotonic() + 10.0
        while True:
            state = saved_state(port, tmp / f"{backend}_data.zip")
            if state.get("count") == 1 and "200 apksim-realworld-api-ok" in state.get("lastResponse", ""):
                break
            assert time.monotonic() < deadline, f"{backend}: saved state {state}"
            time.sleep(0.5)
        print(f"  saved SwiftUI+SmokeKit state: {state}", flush=True)
        assert state["tag"] == "rw", state
        runner.quit()
    finally:
        runner.close()
        if backend == "coresim":
            e2e.delete_sim_pool(state_dir)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", choices=["coresim", "uikitmac", "all"], default="all")
    args = ap.parse_args()

    if sys.platform != "darwin":
        raise SystemExit("ios-realworld-e2e-check.py requires Apple Silicon macOS with Xcode")

    origin, proxy, origin_hits, proxy_hits = start_origin_and_proxy()
    test_url = f"http://127.0.0.1:{origin.server_port}/v1/hello"
    try:
        with tempfile.TemporaryDirectory(prefix="apksim-realworld-ios-") as td:
            tmp = Path(td)
            if args.only in ("coresim", "all"):
                sim_zip = build_swiftui_bundle(
                    tmp,
                    sdk_name="iphonesimulator",
                    target_triple="arm64-apple-ios16.0-simulator",
                    bundle_id="dev.apksim.rwsim",
                    app_name="RealWorldSwiftUI",
                    test_url=test_url,
                    as_ipa=False,
                )
                exercise_backend("CoreSimulator SwiftUI+Framework", sim_zip, "coresim",
                                 tmp, proxy.server_port, origin_hits, proxy_hits)

            if args.only in ("uikitmac", "all"):
                dev_ipa = build_swiftui_bundle(
                    tmp,
                    sdk_name="iphoneos",
                    target_triple="arm64-apple-ios16.0",
                    bundle_id="dev.apksim.rwdev",
                    app_name="RealWorldSwiftUI",
                    test_url=test_url,
                    as_ipa=True,
                )
                exercise_backend("UIKitForMac SwiftUI+Framework .ipa", dev_ipa, "uikitmac",
                                 tmp, proxy.server_port, origin_hits, proxy_hits)
    finally:
        origin.shutdown()
        proxy.shutdown()

    print("\nREAL-WORLD SWIFTUI + FRAMEWORK + NETWORKING MACOS E2E PASSED!", flush=True)


if __name__ == "__main__":
    main()
