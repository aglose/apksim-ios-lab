#!/usr/bin/env python3
"""Comprehensive multi-process E2E test suite for apksim iOS support on Linux.

Exercises real multi-process flows end-to-end using APKSIM_IOS_RUNNER=scripts/ios_mock_runner.py:
  1. Real `apksim serve --allow-beam` + real `apksim beam` agent E2E:
     - Upload synthetic .ipa (device arm64, binary plist, hyphenated bundle ID) AND .app.zip (sim arm64)
     - Verify /beam/hello advertises `"ios": true`
     - Fetch BeamTickets, download via /api/beam/app and /api/beam/apk, launch via Beam agent,
       verify binary JPEG frames stream over WebSocket and cache reuse on second start
     - Full "With its data" handoff: mutate state + write sentinel file into first iOS session's
       container, trigger WebSocket `handoff` (`export-data` -> `SlotPack.wrapContainer` ->
       `GET /api/beam/data` -> `SlotPack.unpack` -> the target session's data slot), and verify
       both the sentinel file and mutated UI state appear inside the target session's container
  2. Live `Serve --inspect-network` + `StandaloneProxy` HTTP & HTTPS MITM + HAR record & replay E2E:
     - Serve `--inspect-network` spawns StandaloneProxy, passes `--ios-net-proxy` + `--ios-ca-cert`,
       enforces SSRF loopback protection (403), and toggles `network offline` (503) over WebSocket
     - Live StandaloneProxy with `--mitm --allow-loopback --record` + local HTTP & HTTPS servers:
       a) live HTTP & HTTPS MITM requests flow through proxy (trusting only `--ios-ca-cert`)
       b) `network offline` blocks both HTTP and HTTPS requests (503)
       c) `network save` writes HAR; after shutting down BOTH origin servers, a second
          StandaloneProxy in `--replay` mode serves both recorded HTTP and HTTPS MITM responses
          (`X-Apksim-Replay: recorded`) and returns 599 for unmatched paths
  3. Live `scripts/mcp.py` JSON-RPC E2E over stdio:
     - `initialize` + `notifications/initialized` + `tools/list` + `tools/call` for launching
       `.app` and `.ipa`, `screenshot`, `inspect` (UI tree), `tap` by text, `device` (`appearance`
       & `biometrics`), and `quit`
  4. Live `scripts/crawl.py` + `scripts/ctl.py` + `scripts/drive.py` E2E:
     - Full crawl of synthetic `.app.zip`, verifying multi-screen discovery, `crawl.json`,
       `report.html`, and PNG screenshots with zero crashes
"""
import base64
import hashlib
import http.client
import http.server
import json
import os
import pathlib
import plistlib
import re
import shutil
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
LAUNCHER = os.path.join(ROOT, "apksim")
MOCK_RUNNER = os.path.join(ROOT, "scripts", "ios_mock_runner.py")
MCP = os.path.join(ROOT, "scripts", "mcp.py")
CRAWL = os.path.join(ROOT, "scripts", "crawl.py")
CTL = os.path.join(ROOT, "scripts", "ctl.py")
DRIVE = os.path.join(ROOT, "scripts", "drive.py")
APKSIM_JAR = os.path.join(ROOT, "work", "apksim.jar")

FAILS = []


def check(cond, msg):
    print(("ok   " if cond else "FAIL ") + msg, flush=True)
    if not cond:
        FAILS.append(msg)


def jdk_bin(tool):
    jdk25 = "/usr/lib/jvm/java-25-openjdk-amd64"
    cand = os.path.join(jdk25, "bin", tool)
    if os.path.isfile(cand):
        return cand
    return shutil.which(tool) or tool


def base_env(state_dir, extra=None):
    env = dict(os.environ)
    env["APKSIM_HOME"] = state_dir
    env["APKSIM_STANDBY"] = "0"
    env["APKSIM_IOS_RUNNER"] = MOCK_RUNNER
    jdk25 = "/usr/lib/jvm/java-25-openjdk-amd64"
    if os.path.isdir(jdk25):
        env.setdefault("JAVA_HOME", jdk25)
        env.setdefault("APKSIM_JAVA", os.path.join(jdk25, "bin", "java"))
    if extra:
        env.update(extra)
    return env


def free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def stop_proc(proc, timeout=8):
    if proc is None:
        return
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=5)


def drain_lines(stream, sink, pattern=None, hit_event=None, hit_out=None):
    def _run():
        try:
            for ln in stream:
                s = ln.rstrip("\n")
                sink.append(s)
                if pattern and hit_out is not None and hit_out[0] is None:
                    m = re.search(pattern, s)
                    if m:
                        hit_out[0] = m
                        if hit_event:
                            hit_event.set()
        except Exception:
            pass
        finally:
            if hit_event:
                hit_event.set()

    t = threading.Thread(target=_run, daemon=True)
    t.start()
    return t


# ------------------------------------------------------------------ synthetic iOS fixtures

def make_macho_64(cpu_type=0x0100000C, platform=7, encrypted=False):
    lc_build = struct.pack("<IIIIII", 0x32, 24, platform, 0x00100000, 0x00120000, 0)
    cmds = lc_build
    ncmds = 1
    if encrypted:
        cmds += struct.pack("<IIIIII", 0x2C, 24, 0x4000, 0x4000, 1, 0)
        ncmds += 1
    hdr = struct.pack("<IIIIIIII", 0xFEEDFACF, cpu_type, 0, 2, ncmds, len(cmds), 0, 0)
    return hdr + cmds + b"\x00" * 64


def make_info_plist(bundle_id, display_name, executable, dt_platform, binary=False):
    obj = {
        "CFBundleIdentifier": bundle_id,
        "CFBundleDisplayName": display_name,
        "CFBundleName": display_name,
        "CFBundleExecutable": executable,
        "CFBundleShortVersionString": "2.0.1",
        "CFBundleVersion": "99",
        "MinimumOSVersion": "16.0",
        "DTPlatformName": dt_platform,
        "UIDeviceFamily": [1, 2],
    }
    return plistlib.dumps(obj, fmt=plistlib.FMT_BINARY if binary else plistlib.FMT_XML)


def create_fixtures(tmp):
    sim_zip = os.path.join(tmp, "SimApp.app.zip")
    with zipfile.ZipFile(sim_zip, "w") as zf:
        zf.writestr("SimApp.app/Info.plist",
                    make_info_plist("com.e2e.simapp", "Sim E2E", "SimApp", "iphonesimulator", binary=False))
        zf.writestr("SimApp.app/SimApp", make_macho_64(platform=7, encrypted=False))

    dev_ipa = os.path.join(tmp, "DeviceApp.ipa")
    with zipfile.ZipFile(dev_ipa, "w") as zf:
        zf.writestr("Payload/DeviceApp.app/Info.plist",
                    make_info_plist("com.e2e-org.dev-app", "Device E2E", "DeviceApp", "iphoneos", binary=True))
        zf.writestr("Payload/DeviceApp.app/DeviceApp", make_macho_64(platform=2, encrypted=False))

    dir_app = os.path.join(tmp, "DirApp.app")
    os.makedirs(dir_app, exist_ok=True)
    with open(os.path.join(dir_app, "Info.plist"), "wb") as f:
        f.write(make_info_plist("com.e2e.dirapp", "Dir E2E", "DirApp", "iphonesimulator", binary=False))
    with open(os.path.join(dir_app, "DirApp"), "wb") as f:
        f.write(make_macho_64(platform=7, encrypted=False))

    return sim_zip, dev_ipa, dir_app


# ------------------------------------------------------------------ HTTP / WebSocket / Control helpers

def http_req(port, method, path, origin=None, body=None, headers=None, timeout=30):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)
    h = {"Host": f"127.0.0.1:{port}"}
    if origin:
        h["Origin"] = origin
    if isinstance(body, (dict, list)):
        body = json.dumps(body).encode("utf-8")
        h["Content-Type"] = "application/json"
    if headers:
        h.update(headers)
    try:
        c.request(method, path, body=body, headers=h)
    except (BrokenPipeError, ConnectionResetError):
        pass
    r = c.getresponse()
    data = r.read()
    hdrs = {k.lower(): v for k, v in r.getheaders()}
    c.close()
    return r.status, hdrs, data


def wait_http_ok(port, path, timeout=25.0, proc=None):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if proc is not None and proc.poll() is not None:
            return False
        try:
            st, _, _ = http_req(port, "GET", path, timeout=2)
            if st == 200:
                return True
        except OSError:
            pass
        time.sleep(0.15)
    return False


class WsClient:
    def __init__(self, port, path, origin=None, timeout=15.0):
        self.sock = socket.create_connection(("127.0.0.1", port), timeout=timeout)
        self.sock.settimeout(timeout)
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        orig = origin or f"http://127.0.0.1:{port}"
        req = (
            f"GET {path} HTTP/1.1\r\n"
            f"Host: 127.0.0.1:{port}\r\n"
            f"Origin: {orig}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n\r\n"
        )
        self.sock.sendall(req.encode("ascii"))
        resp = b""
        while b"\r\n\r\n" not in resp:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise EOFError("WS handshake EOF")
            resp += chunk
        head, extra = resp.split(b"\r\n\r\n", 1)
        if b"101 " not in head.splitlines()[0]:
            raise RuntimeError(f"WS upgrade failed: {head.splitlines()[0]!r}")
        self.buf = bytearray(extra)
        self.texts = []
        self.frames = []
        self.info = None
        self.stats = {}

    def _need(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise EOFError("WS EOF")
            self.buf.extend(chunk)
        out = bytes(self.buf[:n])
        del self.buf[:n]
        return out

    def read_one(self):
        b0, b1 = self._need(2)
        op = b0 & 0x0F
        length = b1 & 0x7F
        if length == 126:
            length = struct.unpack(">H", self._need(2))[0]
        elif length == 127:
            length = struct.unpack(">Q", self._need(8))[0]
        payload = self._need(length)
        return op, payload

    def send_text(self, text):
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
        self.sock.sendall(bytes(hdr) + masked)

    def send_pong(self, payload):
        mask = os.urandom(4)
        hdr = bytearray([0x8A, 0x80 | len(payload)])
        hdr.extend(mask)
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
        self.sock.sendall(bytes(hdr) + masked)

    def pump(self, seconds=10.0, until=None):
        deadline = time.time() + seconds
        while time.time() < deadline:
            if until and until():
                return True
            rem = max(0.05, deadline - time.time())
            self.sock.settimeout(min(rem, 1.0))
            try:
                op, payload = self.read_one()
            except socket.timeout:
                continue
            except (EOFError, OSError):
                break
            if op == 1:
                txt = payload.decode("utf-8", errors="replace")
                self.texts.append(txt)
                if txt.startswith("i "):
                    try:
                        self.info = json.loads(txt[2:])
                    except Exception:
                        pass
                elif txt.startswith("s "):
                    try:
                        self.stats = json.loads(txt[2:])
                    except Exception:
                        pass
            elif op == 2:
                self.frames.append(payload)
                self.send_text("ack")
            elif op == 9:
                self.send_pong(payload)
            elif op == 8:
                break
        return bool(until()) if until else True

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


def read_line_raw(sock):
    buf = bytearray()
    while True:
        b = sock.recv(1)
        if not b:
            raise EOFError("EOF before newline")
        if b == b"\n":
            return buf.decode("utf-8", errors="replace").rstrip("\r")
        buf.extend(b)


def send_ctl(port, cmd, timeout=15.0):
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(timeout)
        s.sendall((cmd + "\n").encode("utf-8"))
        return read_line_raw(s)


def find_runner_port(state_dir, pid=None, timeout=10.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        tmp_dir = os.path.join(state_dir, "tmp")
        if os.path.isdir(tmp_dir):
            if pid:
                pfile = os.path.join(tmp_dir, str(pid), "control.port")
                if os.path.isfile(pfile):
                    try:
                        return int(open(pfile).read().strip())
                    except ValueError:
                        pass
            else:
                for ent in sorted(os.listdir(tmp_dir)):
                    pfile = os.path.join(tmp_dir, ent, "control.port")
                    if os.path.isfile(pfile):
                        try:
                            return int(open(pfile).read().strip())
                        except ValueError:
                            pass
        time.sleep(0.1)
    return None


def parse_stats_kv(line):
    out = {}
    for tok in line.split():
        if "=" in tok:
            k, v = tok.split("=", 1)
            out[k] = v
    return out


# ------------------------------------------------------------------ 1. Real Serve + Beam + Handoff E2E

def test_serve_beam_and_handoff(tmp, sim_zip, dev_ipa):
    print("\n=== 1. Real Serve (--allow-beam) + Real Beam Agent + Data Handoff E2E ===", flush=True)
    serve_state = os.path.join(tmp, "state-serve")
    beam_state = os.path.join(tmp, "state-beam")
    empty_apps = os.path.join(tmp, "serve-apps-initial")
    os.makedirs(serve_state, exist_ok=True)
    os.makedirs(beam_state, exist_ok=True)
    os.makedirs(empty_apps, exist_ok=True)

    sp = free_port()
    gp = free_port()
    S = f"http://127.0.0.1:{sp}"

    serve_env = base_env(serve_state)
    beam_env = base_env(beam_state, {"APKSIM_BEAM_CONSENT": "allow"})

    serve_logs = []
    beam_logs = []
    serve_proc = subprocess.Popen(
        [LAUNCHER, "serve", "--port", str(sp), "--apps", empty_apps,
         "--allow-beam", "--beam-port", str(gp), "--warm-standby", "0"],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=serve_env,
    )
    drain_lines(serve_proc.stderr, serve_logs)

    # Launch the real `apksim beam` JVM (exact command from `apksim` line 1329); on Linux pass
    # -Dos.name=Mac OS X so we test the real Beam agent end-to-end without weakening Serve.java's
    # production macOS sandbox guard.
    beam_cmd = [
        jdk_bin("java"), "-XX:+UseSerialGC", "-Xmx256m",
        "-Dos.name=Mac OS X",
        f"-Dapksim.root={ROOT}",
        f"-Dapksim.state={beam_state}",
        f"-Dapksim.runtime={os.path.join(ROOT, 'work', 'runtime')}",
        "-cp", APKSIM_JAR,
        "dev.apksim.serve.Serve",
        "--beam", "--port", str(gp),
    ]
    beam_proc = subprocess.Popen(
        beam_cmd,
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=beam_env,
    )
    drain_lines(beam_proc.stderr, beam_logs)

    try:
        serve_up = wait_http_ok(sp, "/api/health", timeout=25, proc=serve_proc)
        beam_up = wait_http_ok(gp, "/beam/hello", timeout=25, proc=beam_proc)
        check(serve_up, f"serve came up on :{sp} (tail={serve_logs[-3:]})")
        check(beam_up, f"beam agent came up on :{gp} (tail={beam_logs[-3:]})")
        if not (serve_up and beam_up):
            return

        # 1a. Verify /beam/hello advertises "ios": true
        st, _, body = http_req(gp, "GET", "/beam/hello", origin=S)
        hello = json.loads(body) if st == 200 else {}
        check(st == 200 and hello.get("ios") is True,
              f"/beam/hello advertises ios=true (status={st}, ios={hello.get('ios')})")

        # 1b. Upload synthetic .ipa AND .app.zip to serve via /api/upload (X-Filename header)
        ipa_bytes = open(dev_ipa, "rb").read()
        ipa_sha = hashlib.sha256(ipa_bytes).hexdigest()
        st_u1, _, b_u1 = http_req(
            sp, "POST", "/api/upload", origin=S,
            body=ipa_bytes, headers={"Content-Type": "application/octet-stream", "X-Filename": "DeviceApp.ipa"},
        )
        u1 = json.loads(b_u1) if st_u1 == 200 else {}
        check(st_u1 == 200 and u1.get("id") and u1.get("name") == "DeviceApp.ipa"
              and u1.get("platform") == "ios" and u1.get("iosTarget") == "device",
              f"uploaded DeviceApp.ipa to serve (st={st_u1}, resp={b_u1.decode(errors='replace')[:200]})")

        sim_bytes = open(sim_zip, "rb").read()
        sim_sha = hashlib.sha256(sim_bytes).hexdigest()
        st_u2, _, b_u2 = http_req(
            sp, "POST", "/api/upload", origin=S,
            body=sim_bytes, headers={"Content-Type": "application/octet-stream", "X-Filename": "SimApp.app.zip"},
        )
        u2 = json.loads(b_u2) if st_u2 == 200 else {}
        check(st_u2 == 200 and u2.get("id") and u2.get("name") == "SimApp.app.zip"
              and u2.get("platform") == "ios" and u2.get("iosTarget") == "simulator",
              f"uploaded SimApp.app.zip to serve (st={st_u2}, resp={b_u2.decode(errors='replace')[:200]})")

        if not (u1.get("id") and u2.get("id")):
            return

        # 1c. Fetch BeamTickets for BOTH archives and verify /api/beam/app and /api/beam/apk
        st_t1, _, b_t1 = http_req(sp, "GET", f"/api/apps/{u1['id']}/beam", origin=S)
        t1 = json.loads(b_t1) if st_t1 == 200 else {}
        check(st_t1 == 200 and t1.get("sha256") == ipa_sha and t1.get("ticket", "").startswith("v1."),
              f"fetched BeamTicket for DeviceApp.ipa (st={st_t1}, bundleId={t1.get('bundleId')})")

        st_dl_app, _, dl_app_bytes = http_req(sp, "GET", f"/api/beam/app?ticket={urllib.parse.quote(t1.get('ticket', ''))}")
        check(st_dl_app == 200 and hashlib.sha256(dl_app_bytes).hexdigest() == ipa_sha,
              f"GET /api/beam/app downloaded exact .ipa bytes ({len(dl_app_bytes)}B)")

        st_t2, _, b_t2 = http_req(sp, "GET", f"/api/apps/{u2['id']}/beam", origin=S)
        t2 = json.loads(b_t2) if st_t2 == 200 else {}
        check(st_t2 == 200 and t2.get("sha256") == sim_sha and t2.get("ticket", "").startswith("v1."),
              f"fetched BeamTicket for SimApp.app.zip (st={st_t2}, bundleId={t2.get('bundleId')})")

        st_dl_apk, _, dl_apk_bytes = http_req(sp, "GET", f"/api/beam/apk?ticket={urllib.parse.quote(t2.get('ticket', ''))}")
        check(st_dl_apk == 200 and hashlib.sha256(dl_apk_bytes).hexdigest() == sim_sha,
              f"GET /api/beam/apk downloaded exact .app.zip bytes ({len(dl_apk_bytes)}B)")

        # 1d. Beam start for DeviceApp.ipa via /api/beam/app -> agent downloads + streams frames!
        start_ipa = {
            "sha256": ipa_sha,
            "name": "DeviceApp.ipa",
            "size": len(ipa_bytes),
            "options": [],
            "ticket": t1["ticket"],
            "url": S + "/api/beam/app",
            "protocol": 3,
        }
        st_bs1, _, b_bs1 = http_req(gp, "POST", "/beam/start", origin=S, body=start_ipa)
        g1 = json.loads(b_bs1) if st_bs1 == 200 else {}
        check(st_bs1 == 200 and g1.get("via") == "download" and "token" in g1,
              f"beam agent downloaded DeviceApp.ipa via /api/beam/app (st={st_bs1}, g={g1})")

        if "token" in g1:
            ws_ipa = WsClient(gp, f"/ws?app={g1['app']}&token={g1['token']}&codec=jpeg&protocol=3", origin=S)
            try:
                ws_ipa.pump(12, until=lambda: ws_ipa.info is not None and len(ws_ipa.frames) >= 1)
                check(ws_ipa.info is not None and ws_ipa.info.get("platform") == "ios",
                      f"beamed .ipa session sent i message with platform=ios ({ws_ipa.info})")
                check(len(ws_ipa.frames) >= 1 and ws_ipa.frames[0][20:22] == b"\xff\xd8" and ws_ipa.frames[0][-2:] == b"\xff\xd9",
                      f"beamed .ipa session streamed valid binary JPEG frames ({len(ws_ipa.frames)} frames)")
                # Send input over Beam WebSocket and verify another frame arrives
                before_n = len(ws_ipa.frames)
                ws_ipa.send_text("biometrics match")
                ws_ipa.pump(5, until=lambda: any(t.startswith("r biometrics:") for t in ws_ipa.texts) and len(ws_ipa.frames) > before_n)
                check(any(t.startswith("r biometrics:") for t in ws_ipa.texts),
                      "beamed .ipa session handled biometrics match over WebSocket")
            finally:
                ws_ipa.close()

        # Verify cache hit on second Beam start for DeviceApp.ipa
        st_bs1b, _, b_bs1b = http_req(gp, "POST", "/beam/start", origin=S, body=start_ipa)
        g1b = json.loads(b_bs1b) if st_bs1b == 200 else {}
        check(st_bs1b == 200 and g1b.get("via") == "cache" and "token" in g1b,
              f"second beam start for DeviceApp.ipa served from cache (via={g1b.get('via')})")

        # The owner is asked about the name the page gives, and told that an Android app runs in the sandbox: an iOS
        # build, which does not, must not run under an Android app's name.
        st_as, _, b_as = http_req(gp, "POST", "/beam/start", origin=S, body=dict(start_ipa, name="Harmless.apk"))
        g_as = json.loads(b_as) if st_as == 200 else {}
        said, frames = [b_as.decode(errors="replace")], 0
        if "token" in g_as:
            ws_as = WsClient(gp, f"/ws?app={g_as['app']}&token={g_as['token']}&codec=jpeg&protocol=3", origin=S)
            try:
                ws_as.pump(12, until=lambda: len(ws_as.frames) >= 1 or any(t.startswith("x ") for t in ws_as.texts))
                said, frames = ws_as.texts, len(ws_as.frames)
            finally:
                ws_as.close()
        check(frames == 0 and any("iOS" in t for t in said),
              f"an iOS build sent as Harmless.apk is refused ({frames} frames, {said[-1][:160]!r})")

        # 1e. "With its data" handoff E2E on SimApp.app.zip:
        #     Start on Serve -> mutate UI + write sentinel file into container -> send `handoff`
        #     -> beam agent fetches /api/beam/data -> target runner starts on it -> verify!
        ws_src = WsClient(sp, f"/ws?app={u2['id']}&codec=jpeg", origin=S)
        handoff_msg = {}
        try:
            ws_src.pump(12, until=lambda: ws_src.info is not None and len(ws_src.frames) >= 1 and ws_src.stats.get("pid", 0) > 0)
            src_pid = ws_src.stats.get("pid", 0)
            check(len(ws_src.frames) >= 1 and src_pid > 0,
                  f"source SimApp.app.zip session running on serve (pid={src_pid}, frames={len(ws_src.frames)})")

            src_ctl_port = find_runner_port(serve_state, pid=src_pid)
            check(src_ctl_port is not None, f"found source runner control port ({src_ctl_port})")
            if src_ctl_port:
                st_kv = parse_stats_kv(send_ctl(src_ctl_port, "stats"))
                src_data_dir = st_kv.get("data", "")
                check(bool(src_data_dir) and os.path.isdir(src_data_dir),
                      f"source runner reported container dir ({src_data_dir})")
                # Mutate via WebSocket controls AND write a sentinel file into Documents/
                # Send `type` (quiet) before `tap-text` (replied) so `r tap-text:` is a strict FIFO barrier.
                ws_src.send_text("type handoff-marker-77")
                ws_src.send_text("tap-text Increment")
                ws_src.pump(5, until=lambda: any("r tap-text:" in t for t in ws_src.texts))
                # Ensure state settled on source runner
                src_nodes = send_ctl(src_ctl_port, "nodes")
                check("Count: 1" in src_nodes and "handoff-marker-77" in src_nodes,
                      f"source session state mutated before handoff ({src_nodes[:120]})")
                sentinel_rel = os.path.join("Documents", "handoff_sentinel.txt")
                sentinel_val = "ios-beam-handoff-verified-9911"
                with open(os.path.join(src_data_dir, sentinel_rel), "w", encoding="utf-8") as f:
                    f.write(sentinel_val)

                # Trigger WebSocket handoff on Serve
                ws_src.send_text("handoff")
                ws_src.pump(20, until=lambda: any(t.startswith("h ") for t in ws_src.texts))
                for t in ws_src.texts:
                    if t.startswith("h "):
                        handoff_msg = json.loads(t[2:])
                        break
        finally:
            ws_src.close()

        h_ticket = handoff_msg.get("ticket", "")
        check(h_ticket.startswith("v1.d") and handoff_msg.get("size", 0) > 0,
              f"serve handoff returned data ticket (msg={handoff_msg})")
        if not h_ticket:
            return

        # Verify GET /api/beam/data?ticket=... produces valid SlotPack wrapping container
        st_hd, _, hd_bytes = http_req(sp, "GET", f"/api/beam/data?ticket={urllib.parse.quote(h_ticket)}")
        check(st_hd == 200 and hd_bytes[:2] == b"PK", f"GET /api/beam/data returned SlotPack ZIP ({len(hd_bytes)}B)")
        if st_hd == 200 and hd_bytes[:2] == b"PK":
            pack_tmp = os.path.join(tmp, "verify-handoff.zip")
            with open(pack_tmp, "wb") as f:
                f.write(hd_bytes)
            with zipfile.ZipFile(pack_tmp) as zf:
                znames = zf.namelist()
                pkg_entry = zf.read("package").decode("utf-8").strip() if "package" in znames else ""
                check(pkg_entry == "com.e2e.simapp" and "slot/Documents/handoff_sentinel.txt" in znames,
                      f"SlotPack.wrapContainer packed package={pkg_entry} and slot/Documents/handoff_sentinel.txt")

        # Start target session on Beam agent WITH handoff data ticket
        start_sim_data = {
            "sha256": sim_sha,
            "name": "SimApp.app.zip",
            "size": len(sim_bytes),
            "options": [],
            "ticket": t2["ticket"],
            "url": S + "/api/beam/apk",
            "data": {"ticket": h_ticket, "url": S + "/api/beam/data"},
            "protocol": 3,
        }
        st_bs2, _, b_bs2 = http_req(gp, "POST", "/beam/start", origin=S, body=start_sim_data)
        g2 = json.loads(b_bs2) if st_bs2 == 200 else {}
        check(st_bs2 == 200 and g2.get("data") is True and "token" in g2,
              f"beam agent accepted SimApp.app.zip with handoff data (st={st_bs2}, g={g2})")

        if "token" in g2:
            ws_dst = WsClient(gp, f"/ws?app={g2['app']}&token={g2['token']}&codec=jpeg&protocol=3", origin=S)
            try:
                ws_dst.pump(12, until=lambda: ws_dst.info is not None and len(ws_dst.frames) >= 1 and ws_dst.stats.get("pid", 0) > 0)
                dst_pid = ws_dst.stats.get("pid", 0)
                check(len(ws_dst.frames) >= 1 and dst_pid > 0,
                      f"target beamed SimApp.app.zip running with frames (pid={dst_pid}, frames={len(ws_dst.frames)})")
                dst_ctl_port = find_runner_port(beam_state, pid=dst_pid)
                check(dst_ctl_port is not None, f"found target runner control port ({dst_ctl_port})")
                if dst_ctl_port:
                    # Wait briefly for import-data to complete if racing with first frame
                    dst_data_dir = ""
                    dst_nodes = ""
                    sentinel_found = False
                    deadline = time.time() + 10
                    while time.time() < deadline:
                        dst_kv = parse_stats_kv(send_ctl(dst_ctl_port, "stats"))
                        dst_data_dir = dst_kv.get("data", "")
                        dst_nodes = send_ctl(dst_ctl_port, "nodes")
                        sp_path = os.path.join(dst_data_dir, "Documents", "handoff_sentinel.txt")
                        if os.path.isfile(sp_path):
                            sentinel_found = True
                            break
                        time.sleep(0.15)
                    sp_path = os.path.join(dst_data_dir, "Documents", "handoff_sentinel.txt")
                    got_val = open(sp_path, encoding="utf-8").read() if os.path.isfile(sp_path) else None
                    check(sentinel_found and got_val == "ios-beam-handoff-verified-9911",
                          f"target iOS container received Documents/handoff_sentinel.txt (got={got_val!r}, dir={dst_data_dir})")
                    check("Count: 1" in dst_nodes and "handoff-marker-77" in dst_nodes,
                          f"target iOS session restored mutated UI state from imported container ({dst_nodes[:140]})")
                    # The runner starts the app in the slot the data was unpacked into: no import under the running app.
                    log = "".join(p.read_text(errors="replace") for p in pathlib.Path(beam_state).rglob("*.log"))
                    check("[serve] iOS data: the app started in the slot" in log and "iOS import-data" not in log,
                          "nothing was imported under the app, which started on its data")
            finally:
                ws_dst.close()
    finally:
        stop_proc(beam_proc)
        stop_proc(serve_proc)


# ------------------------------------------------------------------ 2. Serve + StandaloneProxy HTTP/HTTPS MITM + HAR E2E

def make_local_https_certs(tmp):
    """Creates a local test CA + server cert (SAN IP:127.0.0.1, DNS:localhost) + PKCS12 truststore for JVM."""
    ca_key = os.path.join(tmp, "origin-ca.key")
    ca_crt = os.path.join(tmp, "origin-ca.crt")
    srv_key = os.path.join(tmp, "origin-srv.key")
    srv_csr = os.path.join(tmp, "origin-srv.csr")
    srv_crt = os.path.join(tmp, "origin-srv.crt")
    ext_cfg = os.path.join(tmp, "origin-ext.cnf")
    truststore = os.path.join(tmp, "origin-truststore.p12")

    subprocess.run(
        ["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
         "-nodes", "-keyout", ca_key, "-out", ca_crt, "-days", "2", "-subj", "/CN=ApksimTestOriginCA"],
        check=True, capture_output=True,
    )
    subprocess.run(
        ["openssl", "req", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
         "-nodes", "-keyout", srv_key, "-out", srv_csr, "-subj", "/CN=127.0.0.1"],
        check=True, capture_output=True,
    )
    with open(ext_cfg, "w") as f:
        f.write("basicConstraints=CA:FALSE\nsubjectAltName=IP:127.0.0.1,DNS:localhost\n")
    subprocess.run(
        ["openssl", "x509", "-req", "-in", srv_csr, "-CA", ca_crt, "-CAkey", ca_key,
         "-CAcreateserial", "-out", srv_crt, "-days", "2", "-extfile", ext_cfg],
        check=True, capture_output=True,
    )
    subprocess.run(
        [jdk_bin("keytool"), "-importcert", "-noprompt", "-alias", "origin-ca",
         "-file", ca_crt, "-keystore", truststore, "-storetype", "PKCS12", "-storepass", "changeit"],
        check=True, capture_output=True,
    )
    return srv_crt, srv_key, truststore


def start_origin_servers(tmp):
    """Starts local HTTP and HTTPS test origin servers on ephemeral loopback ports."""
    class OriginHandler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path == "/api/hello":
                body = b"live-http-origin-body-123"
                self.send_response(200)
                self.send_header("Content-Type", "text/plain")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            elif self.path == "/api/secret":
                body = b"live-https-mitm-body-456"
                self.send_response(200)
                self.send_header("Content-Type", "text/plain")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            else:
                body = b"not-found"
                self.send_response(404)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        def log_message(self, *args):
            pass

    http_srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), OriginHandler)
    http_port = http_srv.server_address[1]
    threading.Thread(target=http_srv.serve_forever, daemon=True).start()

    https_srv = None
    https_port = None
    truststore = None
    if shutil.which("openssl"):
        srv_crt, srv_key, truststore = make_local_https_certs(tmp)
        https_srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), OriginHandler)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(certfile=srv_crt, keyfile=srv_key)
        https_srv.socket = ctx.wrap_socket(https_srv.socket, server_side=True)
        https_port = https_srv.server_address[1]
        threading.Thread(target=https_srv.serve_forever, daemon=True).start()

    return http_srv, http_port, https_srv, https_port, truststore


def start_standalone_proxy(ca_dir, extra_args, truststore=None):
    cmd = [jdk_bin("java"), "-Xmx256m"]
    if truststore:
        cmd += [
            f"-Djavax.net.ssl.trustStore={truststore}",
            "-Djavax.net.ssl.trustStoreType=PKCS12",
            "-Djavax.net.ssl.trustStorePassword=changeit",
        ]
    cmd += ["-cp", APKSIM_JAR, "dev.apksim.net.StandaloneProxy", "--ca-dir", ca_dir, *extra_args]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    logs = []
    ev = threading.Event()
    hit = [None]
    drain_lines(proc.stderr, logs, r"\[apksim\] net proxy (127\.0\.0\.1:\d+) ca (.+)", ev, hit)
    ev.wait(15)
    if hit[0] is None:
        stop_proc(proc)
        raise RuntimeError(f"StandaloneProxy did not announce port/ca: {logs}")
    return proc, hit[0].group(1), hit[0].group(2).strip(), logs


def start_mock_via_launcher(state_dir, bundle_path, extra_args):
    env = base_env(state_dir)
    proc = subprocess.Popen(
        [LAUNCHER, "--headless", "--fresh", "--control", "auto", *extra_args, bundle_path],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=env,
    )
    logs = []
    ev = threading.Event()
    hit = [None]
    drain_lines(proc.stderr, logs, r"\[apksim\] control port (\d+)", ev, hit)
    ev.wait(15)
    if hit[0] is None:
        stop_proc(proc)
        raise RuntimeError(f"runner did not announce control port: {logs}")
    return proc, int(hit[0].group(1)), logs


def test_serve_and_standalone_proxy(tmp, sim_zip):
    print("\n=== 2. Live Serve (--inspect-network) + StandaloneProxy HTTP/HTTPS MITM + HAR Record/Replay E2E ===", flush=True)
    http_srv, http_port, https_srv, https_port, truststore = start_origin_servers(tmp)
    check(https_port is not None, "openssl made the HTTPS origin's certificate (without it the HTTPS checks below are left out)")
    try:
        # 2A. Serve --inspect-network wires StandaloneProxy into iOS runner, enforces SSRF guard, and routes WS `network` commands
        s_state = os.path.join(tmp, "state-serve-proxy")
        s_apps = os.path.join(tmp, "apps-serve-proxy")
        os.makedirs(s_state, exist_ok=True)
        os.makedirs(s_apps, exist_ok=True)
        shutil.copy2(sim_zip, os.path.join(s_apps, "SimApp.app.zip"))
        sp = free_port()
        s_logs = []
        s_proc = subprocess.Popen(
            [LAUNCHER, "serve", "--port", str(sp), "--apps", s_apps, "--inspect-network", "--warm-standby", "0"],
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=base_env(s_state),
        )
        drain_lines(s_proc.stderr, s_logs)
        try:
            check(wait_http_ok(sp, "/api/health", timeout=25, proc=s_proc), f"serve --inspect-network came up on :{sp}")
            apps = json.loads(http_req(sp, "GET", "/api/apps")[2])
            app_id = apps[0]["id"]
            ws = WsClient(sp, f"/ws?app={app_id}&codec=jpeg&inspect=1")
            try:
                ws.pump(12, until=lambda: len(ws.frames) >= 1 and ws.stats.get("pid", 0) > 0)
                pid = ws.stats.get("pid", 0)
                rport = find_runner_port(s_state, pid=pid)
                check(rport is not None, f"serve --inspect-network runner control port found ({rport})")
                if rport:
                    nstat = send_ctl(rport, "network status")
                    check("proxy=127.0.0.1:" in nstat and "ca=" in nstat,
                          f"serve passed --ios-net-proxy and --ios-ca-cert to iOS runner ({nstat})")
                    # Default allowLoopback=false blocks loopback SSRF with 403
                    p_ssrf = json.loads(send_ctl(rport, f"netprobe http://127.0.0.1:{http_port}/api/hello"))
                    check(p_ssrf.get("status") == 403, f"serve StandaloneProxy blocks loopback SSRF with 403 ({p_ssrf})")
                    # Toggle offline via Serve WebSocket -> routed directly to StandaloneProxy!
                    ws.send_text("network offline")
                    ws.pump(5, until=lambda: any("r network:" in t and "offline" in t for t in ws.texts))
                    check(any("r network:" in t and "offline" in t for t in ws.texts),
                          "serve WebSocket routed `network offline` to StandaloneProxy")
                    p_off = json.loads(send_ctl(rport, f"netprobe http://127.0.0.1:{http_port}/api/hello"))
                    check(p_off.get("status") == 503, f"serve StandaloneProxy offline blocks request with 503 ({p_off})")
                    ws.send_text("network online")
                    ws.pump(5, until=lambda: any("r network:" in t and "online" in t for t in ws.texts))
            finally:
                ws.close()
        finally:
            stop_proc(s_proc)

        # 2B. Live StandaloneProxy with HTTP + HTTPS MITM + network offline + HAR Record & Offline Replay
        ca_dir = os.path.join(tmp, "proxy-ca")
        har_path = os.path.join(tmp, "ios-recorded.har")
        rec_state = os.path.join(tmp, "state-proxy-rec")
        os.makedirs(rec_state, exist_ok=True)

        p_rec, proxy_hp, ca_crt, _ = start_standalone_proxy(
            ca_dir, ["--mitm", "--allow-loopback", "--record", har_path], truststore=truststore
        )
        r_rec = None
        try:
            check(os.path.isfile(ca_crt) and "BEGIN CERTIFICATE" in open(ca_crt).read(),
                  f"StandaloneProxy generated DeviceCa PEM cert ({ca_crt})")
            r_rec, ctl_port, _ = start_mock_via_launcher(
                rec_state, sim_zip, ["--ios-net-proxy", proxy_hp, "--ios-ca-cert", ca_crt]
            )
            # a) Live HTTP through proxy
            r_http = json.loads(send_ctl(ctl_port, f"netprobe http://127.0.0.1:{http_port}/api/hello"))
            check(r_http.get("status") == 200 and r_http.get("body") == "live-http-origin-body-123",
                  f"live HTTP flowed through StandaloneProxy ({r_http})")

            # b) Live HTTPS MITM through proxy trusting ONLY DeviceCa (--ios-ca-cert)
            if https_port:
                r_https = json.loads(send_ctl(ctl_port, f"netprobe https://127.0.0.1:{https_port}/api/secret"))
                check(r_https.get("status") == 200 and r_https.get("body") == "live-https-mitm-body-456",
                      f"live HTTPS MITM flowed through StandaloneProxy trusting DeviceCa ({r_https})")

            # c) `network offline` blocks both HTTP and HTTPS
            p_rec.stdin.write("network offline\n")
            p_rec.stdin.flush()
            off_ack = p_rec.stdout.readline().strip()
            check("offline" in off_ack, f"StandaloneProxy switched offline ({off_ack})")

            r_http_off = json.loads(send_ctl(ctl_port, f"netprobe http://127.0.0.1:{http_port}/api/hello"))
            check(r_http_off.get("status") == 503, f"network offline blocked HTTP with 503 ({r_http_off})")
            if https_port:
                r_https_off = json.loads(send_ctl(ctl_port, f"netprobe https://127.0.0.1:{https_port}/api/secret"))
                check(r_https_off.get("status") == 503, f"network offline blocked HTTPS CONNECT with 503 ({r_https_off})")

            # d) Restore online and save HAR
            p_rec.stdin.write("network online\nnetwork save\nquit\n")
            p_rec.stdin.flush()
            _ = p_rec.stdout.readline()
            save_ack = p_rec.stdout.readline().strip()
            expected_entries = 2 if https_port else 1
            check(f"saved {expected_entries} entries" in save_ack and os.path.isfile(har_path),
                  f"StandaloneProxy saved HAR with {expected_entries} entries ({save_ack})")
            p_rec.wait(timeout=10)
            send_ctl(ctl_port, "quit")
            r_rec.wait(timeout=10)
        finally:
            stop_proc(r_rec)
            stop_proc(p_rec)

        # Shut down BOTH local origin servers before replay!
        http_srv.shutdown()
        http_srv.server_close()
        http_srv = None
        if https_srv:
            https_srv.shutdown()
            https_srv.server_close()
            https_srv = None

        # e) Offline HAR replay (with both origin servers DEAD!)
        rep_state = os.path.join(tmp, "state-proxy-rep")
        os.makedirs(rep_state, exist_ok=True)
        p_rep, rep_hp, rep_ca, _ = start_standalone_proxy(
            ca_dir, ["--mitm", "--allow-loopback", "--replay", har_path]
        )
        r_rep = None
        try:
            r_rep, rep_ctl, _ = start_mock_via_launcher(
                rep_state, sim_zip, ["--ios-net-proxy", rep_hp, "--ios-ca-cert", rep_ca]
            )
            rr_http = json.loads(send_ctl(rep_ctl, f"netprobe http://127.0.0.1:{http_port}/api/hello"))
            check(rr_http.get("status") == 200
                  and rr_http.get("headers", {}).get("x-apksim-replay") == "recorded"
                  and rr_http.get("body") == "live-http-origin-body-123",
                  f"offline HAR replay served HTTP body with origin server dead ({rr_http})")

            if https_port:
                rr_https = json.loads(send_ctl(rep_ctl, f"netprobe https://127.0.0.1:{https_port}/api/secret"))
                check(rr_https.get("status") == 200
                      and rr_https.get("headers", {}).get("x-apksim-replay") == "recorded"
                      and rr_https.get("body") == "live-https-mitm-body-456",
                      f"offline HAR replay served HTTPS MITM body with origin server dead ({rr_https})")

            rr_miss = json.loads(send_ctl(rep_ctl, f"netprobe http://127.0.0.1:{http_port}/api/never-recorded"))
            check(rr_miss.get("status") == 599, f"offline HAR replay returned 599 for unmatched URL ({rr_miss})")

            send_ctl(rep_ctl, "quit")
            r_rep.wait(timeout=10)
            p_rep.stdin.write("quit\n")
            p_rep.stdin.flush()
            p_rep.wait(timeout=10)
        finally:
            stop_proc(r_rep)
            stop_proc(p_rep)
    finally:
        if http_srv:
            http_srv.shutdown()
            http_srv.server_close()
        if https_srv:
            https_srv.shutdown()
            https_srv.server_close()


# ------------------------------------------------------------------ 3. Live scripts/mcp.py JSON-RPC E2E

def test_mcp_jsonrpc_e2e(tmp, dir_app, dev_ipa):
    print("\n=== 3. Live scripts/mcp.py JSON-RPC E2E ===", flush=True)
    apps_dir = os.path.join(tmp, "mcp-apps")
    state = os.path.join(tmp, "state-mcp")
    out_dir = os.path.join(tmp, "mcp-out")
    os.makedirs(apps_dir, exist_ok=True)
    os.makedirs(state, exist_ok=True)
    dst_dir_app = os.path.join(apps_dir, "DirApp.app")
    shutil.copytree(dir_app, dst_dir_app)
    dst_ipa = os.path.join(apps_dir, "DeviceApp.ipa")
    shutil.copy2(dev_ipa, dst_ipa)

    proc = subprocess.Popen(
        [sys.executable, MCP, "--apps", apps_dir, "--out", out_dir, "--apksim", LAUNCHER],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, env=base_env(state),
    )
    mcp_err = []
    drain_lines(proc.stderr, mcp_err)
    req_id = [0]

    def rpc(method, params=None):
        req_id[0] += 1
        msg = {"jsonrpc": "2.0", "id": req_id[0], "method": method, "params": params or {}}
        proc.stdin.write(json.dumps(msg) + "\n")
        proc.stdin.flush()
        line = proc.stdout.readline()
        assert line, f"mcp closed stdout unexpectedly (stderr={mcp_err[-5:]})"
        return json.loads(line)

    def notify(method, params=None):
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        proc.stdin.write(json.dumps(msg) + "\n")
        proc.stdin.flush()

    def call_tool(name, **kwargs):
        r = rpc("tools/call", {"name": name, "arguments": kwargs})
        res = r.get("result", {})
        txt = "".join(c.get("text", "") for c in res.get("content", []) if c.get("type") == "text")
        return txt, res

    try:
        # 1. initialize + notifications/initialized
        init = rpc("initialize", {
            "protocolVersion": "2025-11-25",
            "capabilities": {},
            "clientInfo": {"name": "e2e-test", "version": "1.0"},
        })
        init_res = init.get("result", {})
        check(init_res.get("protocolVersion") == "2025-11-25"
              and init_res.get("serverInfo", {}).get("name") == "apksim",
              f"mcp initialize handshake ok ({init_res.get('serverInfo')})")
        notify("notifications/initialized")

        # 2. tools/list
        tl = rpc("tools/list").get("result", {})
        tools = {t["name"]: t for t in tl.get("tools", [])}
        check({"launch", "screenshot", "inspect", "nodes", "tap", "device", "quit"}.issubset(tools),
              f"mcp tools/list exposed expected tools ({len(tools)} tools)")
        dev_settings = tools.get("device", {}).get("inputSchema", {}).get("properties", {}).get("setting", {}).get("enum", [])
        check("biometrics" in dev_settings and "appearance" in dev_settings,
              "mcp device tool schema includes biometrics and appearance")

        # 3. Launch .app directory bundle
        txt, res = call_tool("launch", apk=dst_dir_app, options=["--ios-backend", "coresim", "--ios-profile", "diet"])
        check(not res.get("isError") and "Dir E2E" in txt and "Increment" in txt,
              f"mcp launched .app bundle ({txt.splitlines()[0] if txt else res})")

        # 4. Screenshot
        _, res_shot = call_tool("screenshot", max_size=320)
        imgs = [c for c in res_shot.get("content", []) if c.get("type") == "image"]
        check(not res_shot.get("isError") and len(imgs) == 1 and base64.b64decode(imgs[0]["data"])[:8] == b"\x89PNG\r\n\x1a\n",
              "mcp screenshot returned valid PNG image")

        # 5. UI tree via inspect action="tree"
        txt_tree, res_tree = call_tool("inspect", action="tree")
        check(not res_tree.get("isError") and "UIWindow" in txt_tree and "increment_button" in txt_tree,
              f"mcp inspect tree returned iOS UIWindow hierarchy ({txt_tree.splitlines()[0] if txt_tree else ''})")

        # 6. Tap by text
        txt_tap, res_tap = call_tool("tap", text="Increment")
        check(not res_tap.get("isError") and "Count: 1" in txt_tap,
              f"mcp tap Increment updated counter to Count: 1")

        # 7. Toggle appearance & biometrics
        txt_app, res_app = call_tool("device", setting="appearance", value="dark")
        check(not res_app.get("isError"), f"mcp device appearance dark succeeded")
        txt_bio, res_bio = call_tool("device", setting="biometrics", value="match")
        check(not res_bio.get("isError"), f"mcp device biometrics match succeeded")

        # 8. Quit .app cleanly
        txt_q, res_q = call_tool("quit")
        check(not res_q.get("isError") and "quit" in txt_q, "mcp quit .app cleanly")

        # 9. Launch .ipa archive and quit cleanly
        txt_ipa, res_ipa = call_tool("launch", apk=dst_ipa, options=["--ios-backend", "uikitmac"])
        check(not res_ipa.get("isError") and "Device E2E" in txt_ipa,
              f"mcp launched .ipa archive ({txt_ipa.splitlines()[0] if txt_ipa else res_ipa})")
        _, res_q2 = call_tool("quit")
        check(not res_q2.get("isError"), "mcp quit .ipa cleanly")
    finally:
        try:
            proc.stdin.close()
        except Exception:
            pass
        stop_proc(proc)


# ------------------------------------------------------------------ 4. Live crawl.py + ctl.py + drive.py E2E

def test_crawl_ctl_drive_e2e(tmp, sim_zip):
    print("\n=== 4. Live scripts/crawl.py + scripts/ctl.py + scripts/drive.py E2E ===", flush=True)
    # 4a. crawl.py against synthetic .app.zip
    crawl_state = os.path.join(tmp, "state-crawl")
    crawl_out = os.path.join(tmp, "crawl-out")
    os.makedirs(crawl_state, exist_ok=True)
    r = subprocess.run(
        [sys.executable, CRAWL, sim_zip, "--out", crawl_out, "--max-screens", "8", "--max-seconds", "30", "-j", "1"],
        capture_output=True, text=True, env=base_env(crawl_state), timeout=60,
    )
    check(r.returncode == 0,
          f"crawl.py exited 0 on SimApp.app.zip (rc={r.returncode}, stderr={r.stderr.strip()[-300:]})")
    cjson_path = os.path.join(crawl_out, "crawl.json")
    report_path = os.path.join(crawl_out, "report.html")
    check(os.path.isfile(cjson_path) and os.path.isfile(report_path),
          "crawl.py wrote crawl.json and report.html")
    if os.path.isfile(cjson_path):
        cj = json.loads(open(cjson_path, encoding="utf-8").read())
        screens = cj.get("screens", [])
        findings = cj.get("findings", [])
        pngs = []
        screens_dir = os.path.join(crawl_out, "screens")
        if os.path.isdir(screens_dir):
            for dp, _, fns in os.walk(screens_dir):
                pngs.extend(os.path.join(dp, fn) for fn in fns if fn.endswith(".png"))
        check(len(screens) >= 2 and len(findings) == 0,
              f"crawl.py discovered {len(screens)} iOS screens with {len(findings)} findings")
        check(len(pngs) >= 2 and all(open(p, "rb").read(8) == b"\x89PNG\r\n\x1a\n" for p in pngs),
              f"crawl.py captured {len(pngs)} valid PNG screenshots")

    # 4b. ctl.py + drive.py against a live ./apksim iOS instance
    ctl_state = os.path.join(tmp, "state-ctl")
    os.makedirs(ctl_state, exist_ok=True)
    proc, port, _ = start_mock_via_launcher(ctl_state, sim_zip, ["--ios-device", "iPhone 16 Pro"])
    try:
        r_list = subprocess.run([sys.executable, CTL, "list"], capture_output=True, text=True,
                                env=base_env(ctl_state), timeout=15)
        check(r_list.returncode == 0 and str(port) in r_list.stdout and "[ios:coresim]" in r_list.stdout,
              f"ctl.py list found running iOS instance ({r_list.stdout.strip()})")
        r_ctl_tap = subprocess.run([sys.executable, CTL, "@com.e2e.simapp", "tap-text", "Increment"],
                                   capture_output=True, text=True, env=base_env(ctl_state), timeout=15)
        check(r_ctl_tap.returncode == 0 and "tapped " in r_ctl_tap.stdout,
              f"ctl.py @bundleId tap-text succeeded ({r_ctl_tap.stdout.strip()})")
        r_drv = subprocess.run(
            [sys.executable, DRIVE, str(port), "nodes", "appearance dark", "biometrics match", "quit"],
            capture_output=True, text=True, env=base_env(ctl_state), timeout=20,
        )
        check(r_drv.returncode == 0 and "Count: 1" in r_drv.stdout and "quit -> ok" in r_drv.stdout,
              "drive.py verified mutated state, toggled controls, and quit cleanly")
        check(proc.wait(timeout=10) == 0, "launcher-dispatched iOS runner exited 0")
    finally:
        stop_proc(proc)


def main():
    if not os.path.isfile(APKSIM_JAR):
        print(f"ERROR: {APKSIM_JAR} not built", file=sys.stderr)
        return 2
    tmp = tempfile.mkdtemp(prefix="apksim-ios-full-e2e-")
    try:
        sim_zip, dev_ipa, dir_app = create_fixtures(tmp)
        test_serve_beam_and_handoff(tmp, sim_zip, dev_ipa)
        test_serve_and_standalone_proxy(tmp, sim_zip)
        test_mcp_jsonrpc_e2e(tmp, dir_app, dev_ipa)
        test_crawl_ctl_drive_e2e(tmp, sim_zip)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    if FAILS:
        print(f"\nios-full-e2e-check: {len(FAILS)} failure(s):", file=sys.stderr)
        for f in FAILS:
            print("  - " + f, file=sys.stderr)
        return 1
    print("\nios-full-e2e-check: ALL CHECKS PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
