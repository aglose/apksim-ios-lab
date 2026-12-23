#!/usr/bin/env python3
"""
End-to-end verification for /tmp/apksim-ios-browser-proto.
Verifies:
  1. Zero JS syntax errors across all .js / .mjs files.
  2. Client-side Mach-O & Info.plist inspector (stored + deflated ZIP, XML + bplist00, thin + FAT, cryptid=0 vs 1).
  3. WASM CoreGraphics runtime + apksim control engine across all required commands and PNG capture.
  4. HTTP container server static assets (200 OK, MIME, COOP/COEP), /api/control, /api/shot.png, /api/beam/status.
"""

import io
import json
import os
import subprocess
import sys
import time
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TEST_PORT = 8097


def assert_eq(actual, expected, msg):
    if actual != expected:
        raise AssertionError(f"{msg}: expected {expected!r}, got {actual!r}")


def check_js_syntax():
    files = [
        ROOT / "server.mjs",
        ROOT / "public" / "app.js",
        ROOT / "public" / "sim-engine.js",
        ROOT / "public" / "macho-inspector.js",
    ]
    for f in files:
        r = subprocess.run(["node", "--check", str(f)], capture_output=True, text=True)
        if r.returncode != 0:
            raise AssertionError(f"Syntax error in {f}: {r.stderr}")
    print(f"[PASS] JS syntax check passed for {len(files)} files")


def check_client_modules_in_node():
    # Also create a real DEFLATE-compressed .ipa in-memory to verify method=8 inflation
    node_script = r"""
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { inspectArchive, buildSyntheticArtifact, buildBinaryPlistDict, buildSyntheticMachOSlice } from './public/macho-inspector.js';
import { createSimEngine } from './public/sim-engine.js';

function assert(cond, msg) {
  if (!cond) throw new Error('ASSERT FAILED: ' + msg);
}

// 1. Test synthetic unencrypted arm64 .ipa (bplist00 + PLATFORM_IOS + cryptid=0)
const arm64Ipa = buildSyntheticArtifact('ipa-arm64-unencrypted');
const r1 = await inspectArchive(arm64Ipa.bytes, arm64Ipa.filename);
assert(r1.plistFormat === 'bplist00', 'r1 plistFormat should be bplist00');
assert(r1.plist.CFBundleIdentifier === 'dev.example.sampleapp', 'r1 bundle id mismatch');
assert(r1.classification === 'UNENCRYPTED_IOS_ARM64_IPA', 'r1 classification mismatch: ' + r1.classification);
assert(r1.macho.container === 'THIN' && r1.macho.slices[0].arch === 'arm64', 'r1 thin arm64 mismatch');
assert(r1.macho.slices[0].platform === 'PLATFORM_IOS', 'r1 platform mismatch');
assert(r1.macho.slices[0].cryptid === 0 && !r1.macho.slices[0].fairPlayEncrypted, 'r1 cryptid should be 0');
assert(r1.browserRunnable === false, 'r1 should not be browserRunnable');

// 2. Test synthetic simulator FAT .app.zip (XML plist + arm64 + x86_64 + PLATFORM_IOSSIMULATOR)
const simApp = buildSyntheticArtifact('app-simulator-fat');
const r2 = await inspectArchive(simApp.bytes, simApp.filename);
assert(r2.plistFormat === 'xml', 'r2 plistFormat should be xml');
assert(r2.plist.CFBundleIdentifier === 'dev.example.simdemo', 'r2 bundle id mismatch');
assert(r2.classification === 'UNENCRYPTED_IOS_SIMULATOR_APP', 'r2 classification mismatch: ' + r2.classification);
assert(r2.macho.container === 'FAT' && r2.macho.sliceCount === 2, 'r2 FAT sliceCount mismatch');
assert(r2.macho.slices.map(s => s.arch).join(',') === 'arm64,x86_64', 'r2 arches mismatch');
assert(r2.macho.slices.every(s => s.platform === 'PLATFORM_IOSSIMULATOR'), 'r2 platform mismatch');

// 3. Test synthetic FairPlay encrypted .ipa (bplist00 + cryptid=1)
const encIpa = buildSyntheticArtifact('ipa-encrypted');
const r3 = await inspectArchive(encIpa.bytes, encIpa.filename);
assert(r3.classification === 'FAIRPLAY_ENCRYPTED_IPA', 'r3 classification mismatch: ' + r3.classification);
assert(r3.macho.slices[0].cryptid === 1 && r3.macho.slices[0].fairPlayEncrypted === true, 'r3 cryptid=1 mismatch');

// 4. Test WASM UIKit bundle
const wasmBundle = buildSyntheticArtifact('wasm-bundle');
const r4 = await inspectArchive(wasmBundle.bytes, wasmBundle.filename);
assert(r4.classification === 'WASM_BROWSER_NATIVE', 'r4 classification mismatch: ' + r4.classification);
assert(r4.browserRunnable === true, 'r4 should be browserRunnable');

// 5. Test DEFLATE-compressed .ipa passed via env path
const deflatedPath = process.env.DEFLATED_IPA_PATH;
if (deflatedPath) {
  const buf = new Uint8Array(fs.readFileSync(deflatedPath));
  const r5 = await inspectArchive(buf, 'DeflatedSample.ipa');
  assert(r5.classification === 'UNENCRYPTED_IOS_ARM64_IPA', 'deflated ipa classification mismatch: ' + r5.classification);
  assert(r5.plist.CFBundleName === 'DeflatedApp', 'deflated ipa plist name mismatch');
}

// 6. Test WASM Simulator Engine & all apksim control commands
const wasmBytes = fs.readFileSync('./public/ios_uikit_runtime.wasm');
const engine = await createSimEngine(wasmBytes);

assert(engine.executeCommand('ping').output === 'pong', 'ping failed');
assert(engine.executeCommand('stats').output.includes('engine=wasm32-coregraphics'), 'stats failed');
assert(engine.executeCommand('display').output.includes('390x844'), 'display initial failed');
assert(engine.executeCommand('nodes').output.includes('+1 Increment'), 'nodes missing +1 Increment');
assert(engine.executeCommand('viewtree').output.includes('UIWindow'), 'viewtree missing UIWindow');

const shot0 = engine.executeCommand('shot');
assert(shot0.ok && shot0.shot.png[0] === 0x89 && shot0.shot.png[1] === 0x50, 'shot0 invalid PNG');

// Tap +1 Increment via tap-text and raw tap
const t1 = engine.executeCommand('tap-text +1 Increment');
assert(t1.ok && engine.getState().counter === 1, 'tap-text increment failed');
const t2 = engine.executeCommand('tap 100 280');
assert(t2.ok && engine.getState().counter === 2, 'raw tap increment failed');

// Maps + Location
assert(engine.executeCommand('tap-text Maps').ok && engine.getState().tabName === 'Maps', 'tab Maps failed');
assert(engine.executeCommand('location 35.6762 139.6503').ok, 'location cmd failed');
assert(engine.getState().location.lat === 35.6762 && engine.getState().location.lng === 139.6503, 'location state mismatch');

// Health + Sensors
assert(engine.executeCommand('tap-text Health').ok && engine.getState().tabName === 'Health', 'tab Health failed');
assert(engine.executeCommand('sensor steps 8420').ok && engine.getState().sensorSteps === 8420, 'sensor steps failed');
assert(engine.executeCommand('health steps 9150').ok && engine.getState().healthSteps === 9150, 'health steps failed');

// Push + Biometrics + Bluetooth
assert(engine.executeCommand('tap-text Push').ok && engine.getState().tabName === 'Push', 'tab Push failed');
assert(engine.executeCommand('biometrics match').ok && engine.getState().biometricsStatus === 'authenticated', 'biometrics match failed');
assert(engine.executeCommand('biometrics nomatch').ok && engine.getState().biometricsStatus === 'failed', 'biometrics nomatch failed');
assert(engine.executeCommand('bluetooth off').ok && engine.getState().bluetooth === 'off', 'bluetooth off failed');
assert(engine.executeCommand('bluetooth on').ok && engine.getState().bluetooth === 'on', 'bluetooth on failed');
assert(engine.executeCommand('push Build Ready for QA').ok && engine.getState().pushActive === true, 'push failed');

// Appearance + Rotate
assert(engine.executeCommand('appearance light').ok && engine.getState().appearance === 'light', 'appearance light failed');
assert(engine.executeCommand('rotate').ok && engine.getState().orientation === 'landscape' && engine.getState().width === 844, 'rotate landscape failed');

const shot1 = engine.executeCommand('shot');
assert(shot1.ok && shot1.shot.width === 844 && shot1.shot.height === 390, 'landscape shot dimensions mismatch');
assert(shot1.shot.png.byteLength !== shot0.shot.png.byteLength, 'screenshots should differ');

console.log(JSON.stringify({
  inspectorChecks: 5,
  controlCommandsChecked: 16,
  portraitPngBytes: shot0.shot.png.byteLength,
  landscapePngBytes: shot1.shot.png.byteLength,
  finalState: engine.getState(),
}));
"""

    # Generate a real DEFLATE-compressed .ipa using Python's zipfile + synthetic Mach-O from node
    deflated_ipa = ROOT / "_tmp_deflated_test.ipa"
    try:
        # Ask node to dump raw synthetic plist+macho bytes or build simple XML + Mach-O here
        xml_plist = b"""<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.example.deflated</string>
  <key>CFBundleName</key><string>DeflatedApp</string>
  <key>CFBundleExecutable</key><string>DeflatedApp</string>
</dict></plist>"""
        # Minimal valid 64-bit little-endian Mach-O (arm64, PLATFORM_IOS, cryptid=0)
        import struct
        lc_build = struct.pack("<IIIIII", 0x32, 24, 2, (17 << 16), (18 << 16), 0)
        lc_enc = struct.pack("<IIIIII", 0x2C, 24, 0x4000, 0x10000, 0, 0)
        cmds = lc_build + lc_enc
        hdr = struct.pack("<IIIIIIII", 0xFEEDFACF, 0x0100000C, 0, 2, 2, len(cmds), 0, 0)
        macho = hdr + cmds

        with zipfile.ZipFile(deflated_ipa, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr("Payload/DeflatedApp.app/Info.plist", xml_plist)
            zf.writestr("Payload/DeflatedApp.app/DeflatedApp", macho)

        env = os.environ.copy()
        env["DEFLATED_IPA_PATH"] = str(deflated_ipa)
        r = subprocess.run(
            ["node", "--input-type=module", "-e", node_script],
            cwd=str(ROOT),
            env=env,
            capture_output=True,
            text=True,
        )
        if r.returncode != 0:
            raise AssertionError(f"Node module test failed:\nSTDOUT: {r.stdout}\nSTDERR: {r.stderr}")
        summary = json.loads(r.stdout.strip().splitlines()[-1])
        print(
            f"[PASS] Client-side Mach-O/plist inspector ({summary['inspectorChecks']} cases incl. DEFLATE) "
            f"& WASM runtime ({summary['controlCommandsChecked']} commands, PNG {summary['portraitPngBytes']}B / {summary['landscapePngBytes']}B)"
        )
    finally:
        if deflated_ipa.exists():
            deflated_ipa.unlink()


def http_get(path):
    url = f"http://127.0.0.1:{TEST_PORT}{path}"
    with urllib.request.urlopen(url, timeout=5) as resp:
        return resp.status, dict(resp.headers.items()), resp.read()


def http_post_control(cmd):
    url = f"http://127.0.0.1:{TEST_PORT}/api/control"
    data = json.dumps({"cmd": cmd}).encode("utf-8")
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"}, method="POST")
    with urllib.request.urlopen(req, timeout=5) as resp:
        return resp.status, json.loads(resp.read().decode("utf-8"))


def check_http_server():
    env = os.environ.copy()
    env["PORT"] = str(TEST_PORT)
    env["HOST"] = "127.0.0.1"
    proc = subprocess.Popen(
        ["node", "server.mjs"],
        cwd=str(ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    try:
        # Wait for server ready
        ready = False
        for _ in range(40):
            try:
                st, _, _ = http_get("/api/health")
                if st == 200:
                    ready = True
                    break
            except Exception:
                time.sleep(0.1)
        if not ready:
            raise AssertionError("Server did not become ready on /api/health")

        # Static asset checks + COOP/COEP headers
        assets = [
            ("/", "text/html"),
            ("/styles.css", "text/css"),
            ("/app.js", "text/javascript"),
            ("/sim-engine.js", "text/javascript"),
            ("/macho-inspector.js", "text/javascript"),
            ("/ios_uikit_runtime.wasm", "application/wasm"),
        ]
        for path, expected_mime in assets:
            st, headers, body = http_get(path)
            assert_eq(st, 200, f"GET {path} status")
            ct = headers.get("Content-Type", "")
            if expected_mime not in ct:
                raise AssertionError(f"GET {path} Content-Type mismatch: {ct}")
            assert_eq(headers.get("Cross-Origin-Opener-Policy"), "same-origin", f"{path} COOP header")
            assert_eq(headers.get("Cross-Origin-Embedder-Policy"), "require-corp", f"{path} COEP header")
            if len(body) == 0:
                raise AssertionError(f"GET {path} empty body")

        # Beam status check
        st, _, beam_raw = http_get("/api/beam/status")
        assert_eq(st, 200, "GET /api/beam/status")
        beam_json = json.loads(beam_raw.decode("utf-8"))
        assert_eq(beam_json["configured"], False, "default beam configured=False")

        # Drive HTTP control commands
        commands = [
            ("ping", "pong"),
            ("stats", "wasm32-coregraphics"),
            ("display", "390x844"),
            ("nodes", "+1 Increment"),
            ("viewtree", "UITabBarController"),
            ("tap-text +1 Increment", "counter=1"),
            ("tap-text Maps", "tab=Maps"),
            ("location 51.5072 -0.1276", "51.5072,-0.1276"),
            ("tap-text Health", "tab=Health"),
            ("sensor steps 7777", "sensor.steps=7777"),
            ("health steps 8888", "health.steps=8888"),
            ("tap-text Push", "tab=Push"),
            ("biometrics match", "authenticated"),
            ("bluetooth off", "bluetooth=off"),
            ("push Hello Container", 'title="Hello"'),
            ("appearance light", "appearance=light"),
            ("rotate", "orientation=landscape"),
            ("shot", "ok shot 844x390"),
        ]
        for cmd, expected_sub in commands:
            st, res = http_post_control(cmd)
            assert_eq(st, 200, f"POST /api/control {cmd}")
            if not res.get("ok") or expected_sub not in res.get("output", ""):
                raise AssertionError(f"Control {cmd!r} unexpected response: {res}")

        # Verify live PNG screenshot endpoint
        st, headers, png = http_get("/api/shot.png")
        assert_eq(st, 200, "GET /api/shot.png")
        if not png.startswith(b"\x89PNG\r\n\x1a\n"):
            raise AssertionError("/api/shot.png did not return a valid PNG header")

        print(f"[PASS] HTTP server verified ({len(assets)} assets + COOP/COEP + {len(commands)} control commands + PNG {len(png)}B)")
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()


def main():
    check_js_syntax()
    check_client_modules_in_node()
    check_http_server()
    print("ALL VERIFICATION CHECKS PASSED")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"[FAIL] {exc}", file=sys.stderr)
        sys.exit(1)
