#!/usr/bin/env python3
"""End-to-end automated check for apksim iOS support (runnable on Linux CI without macOS/Xcode).

Creates synthetic Mach-O + Info.plist fixtures (.ipa, .app.zip, .app), exercises:
  1. scripts/ios_mock_runner.py directly (control commands, HTTP/CSRF guard, drive.py,
     ctl.py discovery, shot PNG, viewtree, nodes, tap-text, appearance, biometrics,
     export-data/import-data round-trip + zip-slip refusal, binary JPEG + viewport stream)
  2. Token auth (--control-token-file) + H.264/still binary stream mode
  3. ./apksim launcher routing via APKSIM_IOS_RUNNER on .ipa
  4. scripts/mcp.py stdio JSON-RPC against an unpacked .app directory bundle, and again with only the
     commands the native runners implement (APKSIM_IOS_MOCK_NATIVE=1)
  5. End-to-end `apksim serve` + Catalog + WebSocket session with iOS apps when work/apksim.jar
     is built with iOS Serve support (--require-serve: fail without it).
"""
import base64
import hashlib
import json
import os
import plistlib
import re
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
MOCK_RUNNER = os.path.join(ROOT, "scripts", "ios_mock_runner.py")
DRIVE = os.path.join(ROOT, "scripts", "drive.py")
CTL = os.path.join(ROOT, "scripts", "ctl.py")
MCP = os.path.join(ROOT, "scripts", "mcp.py")
CRAWL = os.path.join(ROOT, "scripts", "crawl.py")
LAUNCHER = os.path.join(ROOT, "apksim")

FAILS = []
SKIPS = []


def check(cond, msg):
    print(("ok   " if cond else "FAIL ") + msg, flush=True)
    if not cond:
        FAILS.append(msg)


# ------------------------------------------------------------------ synthetic iOS fixtures

def make_macho_64(cpu_type=0x0100000C, platform=7, encrypted=False):
    """Builds a minimal valid 64-bit little-endian Mach-O header with LC_BUILD_VERSION + optional LC_ENCRYPTION_INFO_64."""
    # LC_BUILD_VERSION (0x32), cmdsize=24: platform, minos=16.0.0, sdk=18.0.0, ntools=0
    lc_build = struct.pack("<IIIIII", 0x32, 24, platform, 0x00100000, 0x00120000, 0)
    cmds = lc_build
    ncmds = 1
    if encrypted:
        # LC_ENCRYPTION_INFO_64 (0x2c), cmdsize=24: cryptoff, cryptsize, cryptid=1, pad=0
        cmds += struct.pack("<IIIIII", 0x2C, 24, 0x4000, 0x4000, 1, 0)
        ncmds += 1
    # mach_header_64: magic, cputype, cpusubtype, filetype=MH_EXECUTE(2), ncmds, sizeofcmds, flags, reserved
    hdr = struct.pack("<IIIIIIII", 0xFEEDFACF, cpu_type, 0, 2, ncmds, len(cmds), 0, 0)
    return hdr + cmds + b"\x00" * 64


def make_info_plist(bundle_id, display_name, executable, dt_platform, binary=False):
    obj = {
        "CFBundleIdentifier": bundle_id,
        "CFBundleDisplayName": display_name,
        "CFBundleName": display_name,
        "CFBundleExecutable": executable,
        "CFBundleShortVersionString": "1.2.3",
        "CFBundleVersion": "42",
        "MinimumOSVersion": "16.0",
        "DTPlatformName": dt_platform,
        "UIDeviceFamily": [1, 2],
    }
    fmt = plistlib.FMT_BINARY if binary else plistlib.FMT_XML
    return plistlib.dumps(obj, fmt=fmt)


def create_fixtures(tmp):
    # 1. SimDemo.app.zip (simulator arm64, XML plist)
    sim_zip = os.path.join(tmp, "SimDemo.app.zip")
    with zipfile.ZipFile(sim_zip, "w") as zf:
        zf.writestr("SimDemo.app/Info.plist", make_info_plist("com.example.simdemo", "Sim Demo", "SimDemo", "iphonesimulator", binary=False))
        zf.writestr("SimDemo.app/SimDemo", make_macho_64(platform=7, encrypted=False))

    # 2. DeviceDemo.ipa (unencrypted device arm64, binary plist)
    dev_ipa = os.path.join(tmp, "DeviceDemo.ipa")
    with zipfile.ZipFile(dev_ipa, "w") as zf:
        zf.writestr("Payload/DeviceDemo.app/Info.plist", make_info_plist("com.example.devicedemo", "Device Demo", "DeviceDemo", "iphoneos", binary=True))
        zf.writestr("Payload/DeviceDemo.app/DeviceDemo", make_macho_64(platform=2, encrypted=False))

    # 3. DirDemo.app (directory bundle, simulator arm64)
    dir_app = os.path.join(tmp, "DirDemo.app")
    os.makedirs(dir_app, exist_ok=True)
    with open(os.path.join(dir_app, "Info.plist"), "wb") as f:
        f.write(make_info_plist("com.example.dirdemo", "Dir Demo", "DirDemo", "iphonesimulator", binary=False))
    with open(os.path.join(dir_app, "DirDemo"), "wb") as f:
        f.write(make_macho_64(platform=7, encrypted=False))

    return sim_zip, dev_ipa, dir_app


# ------------------------------------------------------------------ socket / process helpers

def wait_control_port(proc, timeout=15.0):
    port = [None]
    lines = []
    ev = threading.Event()

    def drain():
        for ln in proc.stderr:
            ln = ln.rstrip("\n")
            lines.append(ln)
            m = re.search(r"\[apksim\] control port (\d+)", ln)
            if m and port[0] is None:
                port[0] = int(m.group(1))
                ev.set()
        ev.set()

    t = threading.Thread(target=drain, daemon=True)
    t.start()
    ev.wait(timeout)
    return port[0], lines, t


def recv_exact(sock, n):
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise EOFError(f"EOF after {len(buf)}/{n} bytes")
        buf.extend(chunk)
    return bytes(buf)


def read_line_raw(sock):
    buf = bytearray()
    while True:
        b = sock.recv(1)
        if not b:
            raise EOFError("EOF before newline")
        if b == b"\n":
            return buf.decode("utf-8", errors="replace").rstrip("\r")
        buf.extend(b)


def read_stream_frame(sock):
    hdr = recv_exact(sock, 24)
    length, hw, hh, present_us, encode_us = struct.unpack(">IIIQI", hdr)
    assert length >= 20, f"bad frame len {length}"
    payload = recv_exact(sock, length - 20)
    return hw, hh, present_us, encode_us, payload


def send_ctl(port, cmd, token=None):
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(10)
        if token:
            s.sendall(f"auth {token}\n".encode())
            assert read_line_raw(s) == "ok"
        s.sendall((cmd + "\n").encode())
        return read_line_raw(s)


def send_raw(port, line):
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(5)
        s.sendall(line + b"\n")
        return read_line_raw(s)


def run_drive(port, *cmds, env=None):
    r = subprocess.run([sys.executable, DRIVE, str(port), *cmds], capture_output=True, text=True, env=env, timeout=30)
    return r.returncode, r.stdout, r.stderr


def run_ctl(state_dir, *args):
    env = dict(os.environ, APKSIM_HOME=state_dir)
    r = subprocess.run([sys.executable, CTL, *args], capture_output=True, text=True, env=env, timeout=15)
    return r.returncode, r.stdout, r.stderr


# ------------------------------------------------------------------ test 1: direct mock runner

def test_direct_runner(tmp, sim_zip):
    state = os.path.join(tmp, "state-direct")
    os.makedirs(state, exist_ok=True)
    proc = subprocess.Popen(
        [sys.executable, MOCK_RUNNER, "--state", state, "--headless", "--fresh", "--control", "auto",
         "--ios-backend", "auto", "--ios-profile", "diet", "--ios-device", "iPhone 16", sim_zip],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
    )
    try:
        port, stderr_lines, drainer = wait_control_port(proc)
        check(port is not None and port > 0, f"direct mock runner announced control port ({port})")

        # HTTP/CSRF guard must close silently with 0 bytes
        with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
            s.settimeout(3)
            s.sendall(b"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n")
            data = s.recv(16)
            check(data == b"", "HTTP/CSRF guard closes silently with 0 bytes")

        # Drive commands via scripts/drive.py
        # An installed release keeps its state in a folder with a space (~/Library/Application Support/apksim).
        out_dir = os.path.join(tmp, "Application Support")
        os.makedirs(out_dir)
        shot_path = os.path.join(out_dir, "shot.png")
        vt_path = os.path.join(out_dir, "viewtree.txt")
        rc, out, err = run_drive(
            port,
            "ping",
            "stats",
            "display",
            "nodes",
            "viewtree",
            f"viewtree {vt_path}",
            "tap-text Increment",
            "nodes",
            "type hello-ios",
            "appearance dark",
            "appearance",
            "biometrics match",
            "locale fr-FR",
            "timezone America/New_York",
            "location 37.77 -122.41",
            "open demo://item/7",
            "permission grant camera",
            "clipboard set topsecret",
            "clipboard",
            "rotate landscape",
            "device iphone-16-pro",
            "logcat on",
            "network 3g",
            "settle",
            f"shot --display {shot_path}",
        )
        check(rc == 0, f"drive.py exited 0 (stderr={err.strip()!r})")
        check("ping -> pong" in out, "drive.py ping -> pong")
        check("bundleId=com.example.simdemo" in out and "platform=ios" in out and "backend=coresim" in out,
              "stats reports parsed bundleId, platform=ios, backend=coresim")
        check("tap-text Increment -> tapped " in out, "tap-text Increment tapped node center")
        check("Count: 1" in out, "tap-text Increment mutated UI state to Count: 1")
        check("appearance -> dark" in out, "appearance dark took effect")
        check("biometrics match -> ok" in out, "biometrics match accepted")
        check("clipboard set (9 characters) -> ok" in out and "clipboard -> topsecret" in out,
              "clipboard set redacted in drive.py output and read back")
        check("settle -> settled" in out, "settle returned settled")
        check(os.path.isfile(vt_path) and "UIWindow (com.example.simdemo)" in open(vt_path).read(),
              "viewtree FILE wrote UIWindow hierarchy")

        # Validate shot PNG
        png = open(shot_path, "rb").read()
        check(png[:8] == b"\x89PNG\r\n\x1a\n", "shot wrote valid PNG header")
        pw, ph = struct.unpack(">II", png[16:24])
        check((pw, ph) == (1206, 2622), f"shot PNG dimensions match iphone-16-pro ({pw}x{ph})")

        # Export-data / import-data round-trip + zip-slip rejection
        export_zip = os.path.join(out_dir, "exported-data.zip")
        r_exp = send_ctl(port, f"export-data {export_zip}")
        check(r_exp.startswith("ok ") and os.path.isfile(export_zip), f"export-data packed container ({r_exp})")
        with zipfile.ZipFile(export_zip) as zf:
            names = zf.namelist()
            check("Documents/mock_state.json" in names, "export-data includes Documents/mock_state.json")

        # Mutate counter to 2, then import-data to restore counter back to 1
        send_ctl(port, "tap-text Increment")
        check("Count: 2" in send_ctl(port, "nodes"), "counter incremented to 2 before import-data")
        check(send_ctl(port, f"import-data {export_zip}") == "ok", "import-data succeeded")
        check("Count: 1" in send_ctl(port, "nodes"), "import-data restored counter back to 1")

        # Zip-slip malicious archive MUST be rejected
        evil_zip = os.path.join(tmp, "evil-slip.zip")
        with zipfile.ZipFile(evil_zip, "w") as zf:
            zf.writestr("../escape.txt", b"pwn")
        r_evil = send_ctl(port, f"import-data {evil_zip}")
        check(r_evil.startswith("error:"), f"import-data rejects zip-slip archive ({r_evil})")

        # ctl.py discovery and control
        rc_list, out_list, _ = run_ctl(state, "list")
        check(rc_list == 0 and str(port) in out_list and "SimDemo.app.zip" in out_list and "[ios:coresim]" in out_list,
              f"ctl.py list discovered iOS instance ({out_list.strip()})")
        rc_sel, out_sel, _ = run_ctl(state, "@com.example.simdemo", "ping")
        check(rc_sel == 0 and out_sel.strip() == "pong", "ctl.py @bundleId ping -> pong")

        # Binary stream (JPEG + viewport downscaling + redraw)
        with socket.create_connection(("127.0.0.1", port), timeout=5) as ss:
            ss.settimeout(5)
            ss.sendall(b"stream 80 jpeg bars\n")
            hs = read_line_raw(ss)
            check(hs == "ok stream jpeg", f"stream handshake ({hs})")
            hw, hh, pres, enc, payload = read_stream_frame(ss)
            check(hw == 1206 and hh == 2622 and pres > 0 and payload[:2] == b"\xff\xd8" and payload[-2:] == b"\xff\xd9",
                  f"stream initial JPEG frame valid ({hw}x{hh}, {len(payload)}B)")

            # Viewport downscale
            ss.sendall(b"viewport 400 800\n")
            hw2, hh2, _, _, payload2 = read_stream_frame(ss)
            enc_w, dev_w = hw2 & 0xFFFF, hw2 >> 16
            enc_h, dev_h = hh2 & 0xFFFF, hh2 >> 16
            check(dev_w == 1206 and dev_h == 2622 and enc_w < dev_w and enc_w % 2 == 0 and enc_h % 2 == 0
                  and payload2[:2] == b"\xff\xd8",
                  f"viewport downscaled frame header packed correctly (enc={enc_w}x{enc_h}, dev={dev_w}x{dev_h})")

            # Redraw on separate concurrent control connection triggers frame
            check(send_ctl(port, "redraw") == "ok", "concurrent redraw while streaming")
            hw3, hh3, _, _, payload3 = read_stream_frame(ss)
            check(payload3[:2] == b"\xff\xd8", "redraw emitted fresh JPEG frame on stream")

        # Quit cleanly
        check(send_ctl(port, "quit") == "ok", "quit command answered ok")
        rc_exit = proc.wait(timeout=10)
        drainer.join(2)
        check(rc_exit == 0, f"mock runner exited cleanly (rc={rc_exit})")
        check(not os.path.exists(os.path.join(state, "tmp", str(proc.pid))),
              "discovery directory cleaned up on exit")
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=5)


# ------------------------------------------------------------------ test 2: auth + H.264/still stream

def test_auth_and_h264_still(tmp, dev_ipa):
    token = "0123456789abcdef0123456789abcdef"
    tok_file = os.path.join(tmp, "ctl.token")
    with open(tok_file, "w") as f:
        f.write(token + "\n")
    env = dict(os.environ, APKSIM_IOS_MOCK_CODEC="h264")
    proc = subprocess.Popen(
        [sys.executable, MOCK_RUNNER, "--headless", "--fresh", "--control", "auto",
         "--control-token-file", tok_file, "--ios-backend", "uikitmac", dev_ipa],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=env,
    )
    try:
        port, _, _ = wait_control_port(proc)
        check(port is not None, "token-gated mock runner started")

        # Unauthenticated rejected
        with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
            s.settimeout(5)
            s.sendall(b"ping\n")
            reply = read_line_raw(s)
            check(reply.startswith("error:") and "auth TOKEN" in reply, "unauthenticated control rejected")
        check("auth TOKEN" in send_raw(port, "auth t\u00f6ken".encode()), "a wrong token outside ASCII is answered, not dropped")

        # Authenticated drive.py succeeds
        rc, out, _ = run_drive(port, "ping", env=dict(os.environ, APKSIM_CONTROL_TOKEN_FILE=tok_file))
        check(rc == 0 and "ping -> pong" in out, "drive.py authenticated with APKSIM_CONTROL_TOKEN_FILE")

        # H.264 + settled still PNG stream
        with socket.create_connection(("127.0.0.1", port), timeout=5) as ss:
            ss.settimeout(5)
            ss.sendall(f"auth {token}\n".encode())
            assert read_line_raw(ss) == "ok"
            ss.sendall(b"stream 80 h264 4000 still bars\n")
            hs = read_line_raw(ss)
            check(hs == "ok stream h264", f"h264 stream handshake ({hs})")
            hw, hh, _, _, payload = read_stream_frame(ss)
            check(len(payload) > 5 and payload[0] == 1 and payload[1:5] == b"\x00\x00\x00\x01",
                  "h264 initial frame has keyframe flag=1 and Annex B start code")

            # Settled still PNG (flag=2) arrives automatically
            hw_s, hh_s, _, _, payload_s = read_stream_frame(ss)
            check(len(payload_s) > 9 and payload_s[0] == 2 and payload_s[1:9] == b"\x89PNG\r\n\x1a\n",
                  "h264 still frame has flag=2 and valid PNG magic")

            # Stream client controls: pace, bitrate, key
            ss.sendall(b"pace 10\nbitrate 2000\nkey\n")
            _, _, _, _, payload_k = read_stream_frame(ss)
            check(payload_k[0] == 1, "key command triggered fresh keyframe flag=1")

        send_ctl(port, "quit", token=token)
        check(proc.wait(timeout=10) == 0, "token-gated runner exited 0")

        with open(tok_file, "w") as f:
            f.write("short\n")
        weak = subprocess.run([sys.executable, MOCK_RUNNER, "--headless", "--control", "auto", "--timeout", "5",
                               "--control-token-file", tok_file, dev_ipa], capture_output=True, text=True, timeout=20)
        check(weak.returncode != 0 and "at least 16" in weak.stderr, "a control token under 16 characters is refused")
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=5)


# ------------------------------------------------------------------ test 3: ./apksim launcher via APKSIM_IOS_RUNNER

def test_launcher_dispatch(tmp, dev_ipa):
    state = os.path.join(tmp, "state-launcher")
    os.makedirs(state, exist_ok=True)
    env = dict(os.environ, APKSIM_IOS_RUNNER=MOCK_RUNNER, APKSIM_HOME=state, APKSIM_STANDBY="0")
    proc = subprocess.Popen(
        [LAUNCHER, "--headless", "--fresh", "--control", "auto",
         "--ios-backend", "uikitmac", "--ios-profile", "diet", "--ios-device", "iPhone 16 Pro", dev_ipa],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=env,
    )
    try:
        port, lines, _ = wait_control_port(proc)
        check(port is not None, f"./apksim launcher dispatched to APKSIM_IOS_RUNNER (port={port}, tail={lines[-3:]})")
        if port:
            st = send_ctl(port, "stats")
            check("bundleId=com.example.devicedemo" in st and "backend=uikitmac" in st and "width=1206" in st,
                  f"launcher forwarded --ios-backend/--ios-device/target cleanly ({st})")
            check(send_ctl(port, "quit") == "ok", "launcher-spawned runner quit ok")
            check(proc.wait(timeout=10) == 0, "launcher-spawned runner exited 0")
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=5)


# ------------------------------------------------------------------ test 4: scripts/mcp.py with .app bundle

def test_mcp_ios(tmp, dir_app):
    state = os.path.join(tmp, "state-mcp")
    out_dir = os.path.join(tmp, "mcp-out")
    os.makedirs(state, exist_ok=True)
    env = dict(os.environ, APKSIM_IOS_RUNNER=MOCK_RUNNER, APKSIM_HOME=state, APKSIM_STANDBY="0")
    proc = subprocess.Popen(
        [sys.executable, MCP, "--apps", os.path.dirname(dir_app), "--out", out_dir, "--apksim", LAUNCHER],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env,
    )
    req_id = [0]

    def rpc(method, params=None):
        req_id[0] += 1
        p = dict(params or {})
        p["_meta"] = {"io.modelcontextprotocol/protocolVersion": "2026-07-28"}
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": req_id[0], "method": method, "params": p}) + "\n")
        proc.stdin.flush()
        line = proc.stdout.readline()
        assert line, "mcp closed stdout"
        return json.loads(line)

    def tool(name, **kwargs):
        r = rpc("tools/call", {"name": name, "arguments": kwargs})
        res = r["result"]
        txt = "".join(c.get("text", "") for c in res.get("content", []) if c.get("type") == "text")
        return txt, res

    try:
        disc = rpc("server/discover")["result"]
        check("2026-07-28" in disc.get("supportedVersions", []), "mcp server/discover ok")

        txt, res = tool("launch", apk=dir_app, options=["--ios-backend", "coresim", "--ios-profile", "diet"])
        check(not res.get("isError") and "Dir Demo" in txt and "Increment" in txt,
              f"mcp launched .app directory bundle ({txt.splitlines()[0] if txt else res})")

        txt_tap, res_tap = tool("tap", text="Increment")
        check(not res_tap.get("isError") and "Count: 1" in txt_tap, "mcp tap Increment updated Count: 1")

        txt_bio, res_bio = tool("device", setting="biometrics", value="match")
        check(not res_bio.get("isError"), f"mcp device biometrics match ok ({txt_bio.splitlines()[0] if txt_bio else ''})")

        _, res_shot = tool("screenshot", max_size=256)
        imgs = [c for c in res_shot.get("content", []) if c.get("type") == "image"]
        check(not res_shot.get("isError") and len(imgs) == 1 and base64.b64decode(imgs[0]["data"])[:8] == b"\x89PNG\r\n\x1a\n",
              "mcp screenshot returned valid scaled PNG")

        txt_q, res_q = tool("quit")
        check(not res_q.get("isError") and "quit" in txt_q, "mcp quit iOS instance ok")
    finally:
        try:
            proc.stdin.close()
        except Exception:
            pass
        proc.wait(timeout=10)


def test_mcp_native_verbs(tmp, dir_app):
    """mcp.py and crawl.py against a runner that knows only the native runners' commands (APKSIM_IOS_MOCK_NATIVE)."""
    state = os.path.join(tmp, "state-mcp-native")
    os.makedirs(state, exist_ok=True)
    env = dict(os.environ, APKSIM_IOS_RUNNER=MOCK_RUNNER, APKSIM_HOME=state, APKSIM_STANDBY="0", APKSIM_IOS_MOCK_NATIVE="1")
    proc = subprocess.Popen(
        [sys.executable, MCP, "--apps", os.path.dirname(dir_app), "--out", os.path.join(tmp, "mcp-native-out"),
         "--apksim", LAUNCHER],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env=env,
    )

    def tool(name, **kwargs):
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {
            "name": name, "arguments": kwargs,
            "_meta": {"io.modelcontextprotocol/protocolVersion": "2026-07-28"}}}) + "\n")
        proc.stdin.flush()
        res = json.loads(proc.stdout.readline())["result"]
        return "".join(c.get("text", "") for c in res.get("content", [])), bool(res.get("isError"))

    try:
        txt, bad = tool("launch", apk=dir_app)
        check(not bad and "Increment" in txt, "mcp (native verbs) launched the app")
        txt, bad = tool("nodes")
        check(not bad and '"Increment" click' in txt and "increment_button" not in txt, f"mcp (native verbs) labels hold the text alone ({txt!r})")
        txt, bad = tool("tap", text="Increment")
        check(not bad and "Count: 1" in txt, "mcp (native verbs) tap Increment updated Count: 1")
        for name, args in (("tap", {"text": "Increment", "until": "text=Never"}), ("device", {"setting": "fontscale", "value": "1.3"}),
                           ("inspect", {}), ("record", {"action": "start"})):
            txt, bad = tool(name, **args)
            check(bad and "not supported by instance" in txt, f"mcp (native verbs) {name} {args} fails as unsupported ({txt.splitlines()[0]!r})")
        txt, bad = tool("activity")
        check(not bad and txt.strip().endswith("ViewController"), f"mcp (native verbs) activity names the view controller ({txt!r})")
        tool("quit")
    finally:
        proc.stdin.close()
        proc.wait(timeout=10)

    # uikitmac cannot `restart` its app: the crawl launches it again, for the sweep's offline case with no network.
    for backend in ("coresim", "uikitmac"):
        out = os.path.join(tmp, f"crawl-native-{backend}")
        r = subprocess.run([sys.executable, CRAWL, dir_app, "--out", out, "--max-screens", "3", "--max-seconds", "40",
                            "--start", "demo://item/7", "--sweep", "offline", "--", "--ios-backend", backend],
                           capture_output=True, text=True, env=env, timeout=90)
        if r.returncode == 0:
            with open(os.path.join(out, "crawl.json")) as f:
                doc = json.load(f)
            ids = [x["id"] for x in doc["screens"]]
            check(doc["sweep"]["checked"] == len(ids) and not doc["findings"],
                  f"crawl.py (native verbs, {backend}) opened each screen offline ({doc['sweep']['checked']} cases)")
        else:
            ids = (r.stdout + r.stderr)[-400:]
        check(r.returncode == 0 and ids and all(re.fullmatch(r"(Main|Details)ViewController-[0-9a-f]+", x) for x in ids),
              f"crawl.py (native verbs, {backend}) screen ids ({ids})")


# ------------------------------------------------------------------ test 5: Serve/Catalog E2E (if built with iOS support)

def ws_handshake(sock, host, path):
    key = base64.b64encode(os.urandom(16)).decode("ascii")
    req = (
        f"GET {path} HTTP/1.1\r\n"
        f"Host: {host}\r\n"
        f"Origin: http://{host}\r\n"
        f"Upgrade: websocket\r\n"
        f"Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: {key}\r\n"
        f"Sec-WebSocket-Version: 13\r\n\r\n"
    )
    sock.sendall(req.encode("ascii"))
    resp = b""
    while b"\r\n\r\n" not in resp:
        chunk = sock.recv(4096)
        if not chunk:
            raise EOFError("WS handshake EOF")
        resp += chunk
    head, extra = resp.split(b"\r\n\r\n", 1)
    assert b"101 " in head.splitlines()[0], f"WS upgrade failed: {head.splitlines()[0]!r}"
    return extra


def ws_read_frame(sock, buf):
    def need(n):
        while len(buf) < n:
            chunk = sock.recv(4096)
            if not chunk:
                raise EOFError("WS EOF")
            buf.extend(chunk)
        out = bytes(buf[:n])
        del buf[:n]
        return out

    b0, b1 = need(2)
    op = b0 & 0x0F
    length = b1 & 0x7F
    if length == 126:
        length = struct.unpack(">H", need(2))[0]
    elif length == 127:
        length = struct.unpack(">Q", need(8))[0]
    payload = need(length)
    return op, payload


def ws_send_text(sock, text):
    data = text.encode("utf-8")
    mask = os.urandom(4)
    hdr = bytearray([0x81])
    if len(data) < 126:
        hdr.append(0x80 | len(data))
    else:
        hdr.append(0x80 | 126)
        hdr.extend(struct.pack(">H", len(data)))
    hdr.extend(mask)
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
    sock.sendall(bytes(hdr) + masked)


def skip_serve(why):
    print(f"skip Serve E2E ({why})", flush=True)
    SKIPS.append(f"Serve E2E: {why}")
    if "--require-serve" in sys.argv[1:]:
        FAILS.append(f"Serve E2E skipped: {why}")


def test_serve_e2e(tmp, sim_zip, dev_ipa):
    jar = os.path.join(ROOT, "work", "apksim.jar")
    if not os.path.isfile(jar):
        return skip_serve("work/apksim.jar not built")
    # Verify jar contains iOS Serve + StandaloneProxy support
    with zipfile.ZipFile(jar) as zf:
        names = set(zf.namelist())
        if "dev/apksim/ios/IosArchive.class" not in names or "dev/apksim/net/StandaloneProxy.class" not in names:
            return skip_serve("work/apksim.jar predates iOS support: run scripts/build.sh")

    apps_dir = os.path.join(tmp, "serve-apps")
    os.makedirs(apps_dir, exist_ok=True)
    shutil.copy2(sim_zip, os.path.join(apps_dir, "SimDemo.app.zip"))
    shutil.copy2(dev_ipa, os.path.join(apps_dir, "DeviceDemo.ipa"))
    state = os.path.join(tmp, "state-serve")
    os.makedirs(state, exist_ok=True)

    env = dict(os.environ, APKSIM_IOS_RUNNER=MOCK_RUNNER, APKSIM_HOME=state, APKSIM_STANDBY="0")
    jdk25_java = "/usr/lib/jvm/java-25-openjdk-amd64/bin/java"
    if not env.get("APKSIM_JAVA") and os.path.isfile(jdk25_java):
        env["APKSIM_JAVA"] = jdk25_java
        env["JAVA_HOME"] = "/usr/lib/jvm/java-25-openjdk-amd64"

    proc = subprocess.Popen(
        [LAUNCHER, "serve", "--port", "0", "--apps", apps_dir, "--warm-standby", "0"],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=env,
    )
    serve_err = []
    port = None
    def _drain_serve():
        nonlocal port
        for ln in proc.stderr:
            serve_err.append(ln.rstrip("\n"))
            if m := re.match(r"\[serve\] http://localhost:(\d+)/", ln):
                port = int(m[1])
    threading.Thread(target=_drain_serve, daemon=True).start()
    try:
        # Wait for HTTP server ready
        apps = None
        deadline = time.time() + 20
        while time.time() < deadline and proc.poll() is None:
            if port is None:
                time.sleep(0.2)
                continue
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{port}/api/apps", timeout=2) as r:
                    apps = json.loads(r.read().decode("utf-8"))
                    break
            except Exception:
                time.sleep(0.2)
        check(isinstance(apps, list) and len(apps) >= 2,
              f"Serve /api/apps cataloged iOS apps ({apps}, rc={proc.poll()}, err={serve_err[-4:]})")
        if not apps:
            return
        ios_entries = [a for a in apps if a.get("platform") == "ios"]
        check(len(ios_entries) >= 2, f"Serve tagged iOS catalog entries with platform='ios' ({len(ios_entries)} found)")
        sim_app = next((a for a in ios_entries if a.get("bundleId") == "com.example.simdemo"), ios_entries[0])
        app_id = sim_app["id"]

        # Open a real WebSocket session and verify frame delivery
        with socket.create_connection(("127.0.0.1", port), timeout=10) as s:
            s.settimeout(15)
            extra = ws_handshake(s, f"127.0.0.1:{port}", f"/ws?app={app_id}&codec=jpeg")
            buf = bytearray(extra)
            got_info = False
            got_frame = False
            ws_deadline = time.time() + 15
            while time.time() < ws_deadline and not (got_info and got_frame):
                op, payload = ws_read_frame(s, buf)
                if op == 1:
                    txt = payload.decode("utf-8", errors="replace")
                    if txt.startswith("i "):
                        info = json.loads(txt[2:])
                        if info.get("platform") == "ios":
                            got_info = True
                elif op == 2 and len(payload) > 22:
                    # Binary frame relayed from mock runner: 20-byte header + JPEG
                    if payload[20:22] == b"\xff\xd8":
                        got_frame = True
                        ws_send_text(s, "ack")
                        ws_send_text(s, "tap 200 400")
                elif op == 8:
                    break
            check(got_info, "Serve WebSocket sent session 'i' payload with platform='ios'")
            check(got_frame, "Serve WebSocket relayed binary JPEG frame from iOS runner")
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.kill()


def main():
    tmp = tempfile.mkdtemp(prefix="apksim-ios-e2e-")
    try:
        sim_zip, dev_ipa, dir_app = create_fixtures(tmp)
        test_direct_runner(tmp, sim_zip)
        test_auth_and_h264_still(tmp, dev_ipa)
        test_launcher_dispatch(tmp, dev_ipa)
        test_mcp_ios(tmp, dir_app)
        test_mcp_native_verbs(tmp, dir_app)
        test_serve_e2e(tmp, sim_zip, dev_ipa)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    if FAILS:
        print(f"\nios-e2e-check: {len(FAILS)} failure(s):", file=sys.stderr)
        for f in FAILS:
            print("  - " + f, file=sys.stderr)
        return 1
    print("\nios-e2e-check: all checks passed" + "".join(f" (skipped {x})" for x in SKIPS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
