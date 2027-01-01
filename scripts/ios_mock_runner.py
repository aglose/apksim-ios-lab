#!/usr/bin/env python3
"""Mock iOS runner for Linux CI and local protocol testing (stdlib only).

Implements the canonical `--control` TCP channel and binary `stream` wire protocol
specified in `docs/internals/ios-protocol.md` and `FrameStream.java`, allowing
`apksim`, `apksim serve`, `apksim beam`, `drive.py`, `ctl.py`, `mcp.py`, and
`crawl.py` to exercise iOS `.ipa`, `.app`, and `.app.zip` bundles end to end on
Linux without macOS or Xcode.
"""
import argparse
import hashlib
import hmac
import http.client
import json
import os
import plistlib
import re
import shutil
import signal
import socket
import ssl
import struct
import sys
import tempfile
import threading
import time
import urllib.parse
import zipfile
import zlib

SCRIPTS_DIR = os.path.dirname(os.path.realpath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

# APKSIM_IOS_MOCK_NATIVE=1 answers as the native runners do: these verbs, which only this mock implements, are unknown,
# and with --ios-backend uikitmac `restart` is an error.
NATIVE_VERBS = os.environ.get("APKSIM_IOS_MOCK_NATIVE") == "1"
MOCK_ONLY_VERBS = {"claim", "config", "events", "ui-tree", "ui", "mode", "fontscale", "clock", "a11y",
                   "autofill", "deps", "netprobe"}


# ------------------------------------------------------------------ device presets

DEVICE_PRESETS = {
    "iphone": (1179, 2556, 3),
    "phone": (1179, 2556, 3),
    "iphone-16-pro": (1206, 2622, 3),
    "iphone 16 pro": (1206, 2622, 3),
    "iphone-16": (1179, 2556, 3),
    "iphone 16": (1179, 2556, 3),
    "iphone-se": (750, 1334, 2),
    "iphone se": (750, 1334, 2),
    "ipad": (1640, 2360, 2),
    "ipad-air": (1640, 2360, 2),
    "ipad air": (1640, 2360, 2),
    "ipad-pro": (2064, 2752, 2),
    "ipad pro": (2064, 2752, 2),
    "tablet": (1640, 2360, 2),
}


def parse_device_spec(spec):
    """Returns (width, height, scale) for a preset name or WxH[@SCALE]."""
    if not spec:
        return (1179, 2556, 3)
    key = spec.strip().lower()
    if key in DEVICE_PRESETS:
        return DEVICE_PRESETS[key]
    m = re.fullmatch(r"(\d+)x(\d+)(?:@(\d+(?:\.\d+)?))?", key)
    if m:
        w = max(64, min(4096, int(m.group(1))))
        h = max(64, min(4096, int(m.group(2))))
        sc = max(1, min(4, int(round(float(m.group(3)))))) if m.group(3) else 3
        return (w, h, sc)
    return (1179, 2556, 3)


# ------------------------------------------------------------------ archive metadata

def inspect_target(target):
    """Inspects an iOS .ipa, .app, or .app.zip using scripts/ios_archive.py with stdlib fallback."""
    meta = {
        "bundleId": "com.example.mockios",
        "displayName": os.path.basename(target),
        "version": "1.0",
        "platform": "simulator",
        "recommendedBackend": "coresim",
        "encrypted": False,
        "architectures": ["arm64"],
    }
    try:
        import ios_archive  # type: ignore
        info = ios_archive.inspect_archive(target)
        if isinstance(info, dict):
            meta["bundleId"] = info.get("bundleId") or meta["bundleId"]
            meta["displayName"] = info.get("displayName") or meta["displayName"]
            meta["version"] = info.get("version") or meta["version"]
            meta["platform"] = info.get("iosTarget") or meta["platform"]
            meta["recommendedBackend"] = info.get("recommendedBackend") or meta["recommendedBackend"]
            meta["encrypted"] = bool(info.get("encrypted", False))
            if info.get("architectures"):
                meta["architectures"] = list(info["architectures"])
            return meta
    except Exception as e:
        print(f"[apksim] mock runner: {target}: {e}; using Info.plist alone", file=sys.stderr, flush=True)

    # Minimal stdlib fallback when ios_archive.py is absent or raises.
    plist_bytes = None
    if os.path.isdir(target):
        p = os.path.join(target, "Info.plist")
        if os.path.isfile(p):
            with open(p, "rb") as f:
                plist_bytes = f.read()
    elif zipfile.is_zipfile(target):
        try:
            with zipfile.ZipFile(target) as zf:
                for name in zf.namelist():
                    parts = [p for p in name.split("/") if p]
                    if len(parts) in (2, 3) and parts[-1] == "Info.plist" and parts[-2].endswith(".app"):
                        plist_bytes = zf.read(name)
                        break
        except Exception:
            pass
    if plist_bytes:
        try:
            pl = plistlib.loads(plist_bytes)
            if isinstance(pl, dict):
                meta["bundleId"] = str(pl.get("CFBundleIdentifier") or meta["bundleId"])
                meta["displayName"] = str(
                    pl.get("CFBundleDisplayName") or pl.get("CFBundleName") or meta["displayName"]
                )
                meta["version"] = str(pl.get("CFBundleShortVersionString") or meta["version"])
                dt = str(pl.get("DTPlatformName") or "").lower()
                if "simulator" in dt:
                    meta["platform"] = "simulator"
                    meta["recommendedBackend"] = "coresim"
                elif dt == "iphoneos":
                    meta["platform"] = "device"
                    meta["recommendedBackend"] = "uikitmac"
        except Exception:
            pass
    return meta


# ------------------------------------------------------------------ pure-stdlib PNG & JPEG encoders

def _png_chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def encode_rgb_png(w, h, bg_rgb, accent_rgb):
    """Encodes a valid opaque 8-bit RGB PNG (non-interlaced) in pure stdlib Python."""
    w = max(2, int(w))
    h = max(2, int(h))
    bg = bytes(bg_rgb)
    ac = bytes(accent_rgb)
    bar_h = min(max(4, h // 16), h)
    accent_row = b"\x00" + (ac * w)
    bg_row = b"\x00" + (bg * w)
    raw = (accent_row * bar_h) + (bg_row * (h - bar_h))
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", zlib.compress(raw, 1))
        + _png_chunk(b"IEND", b"")
    )


# Standard ITU-T T.81 Annex K luminance DC Huffman table (categories 0..11)
_DC_BITS = bytes([0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0])
_DC_VALS = bytes([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
_DC_CODES = {
    0: (0b00, 2),
    1: (0b010, 3),
    2: (0b011, 3),
    3: (0b100, 3),
    4: (0b101, 3),
    5: (0b110, 3),
    6: (0b1110, 4),
    7: (0b11110, 5),
    8: (0b111110, 6),
    9: (0b1111110, 7),
    10: (0b11111110, 8),
    11: (0b111111110, 9),
}
# Minimal valid AC Huffman table containing EOB (0x00 -> code 0b00, len 2) and 0x01 -> 0b01, len 2
_AC_BITS = bytes([0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
_AC_VALS = bytes([0x00, 0x01])


def _dc_bits(diff):
    if diff == 0:
        return (0b00, 2)
    ad = abs(diff)
    cat = ad.bit_length()
    code, clen = _DC_CODES[cat]
    val = diff if diff > 0 else ((1 << cat) - 1 + diff)
    return ((code << cat) | val, clen + cat)


class _BitWriter:
    __slots__ = ("buf", "acc", "nbits")

    def __init__(self):
        self.buf = bytearray()
        self.acc = 0
        self.nbits = 0

    def write(self, bits, length):
        self.acc = (self.acc << length) | bits
        self.nbits += length
        while self.nbits >= 8:
            self.nbits -= 8
            b = (self.acc >> self.nbits) & 0xFF
            self.buf.append(b)
            if b == 0xFF:
                self.buf.append(0x00)
        self.acc &= (1 << self.nbits) - 1 if self.nbits else 0

    def finish(self):
        if self.nbits:
            pad = 8 - self.nbits
            b = ((self.acc << pad) | ((1 << pad) - 1)) & 0xFF
            self.buf.append(b)
            if b == 0xFF:
                self.buf.append(0x00)
            self.nbits = 0
            self.acc = 0
        return bytes(self.buf)


_JPEG_CACHE = {}


def encode_solid_jpeg(w, h, rgb):
    """Encodes a standards-compliant baseline JFIF JPEG (4:2:0) of any WxH in pure stdlib Python."""
    w = max(2, int(w))
    h = max(2, int(h))
    key = (w, h, rgb)
    cached = _JPEG_CACHE.get(key)
    if cached is not None:
        return cached
    r, g, b = rgb
    y_val = max(-128, min(127, int(round(0.299 * r + 0.587 * g + 0.114 * b - 128.0))))
    cb_val = max(-128, min(127, int(round(-0.168736 * r - 0.331264 * g + 0.5 * b))))
    cr_val = max(-128, min(127, int(round(0.5 * r - 0.418688 * g - 0.081312 * b))))

    # Quantization table: Q[0] = 8 so DC coeff (8 * c) quantizes directly to c.
    qtable = bytes([8] + [16] * 63)

    # Number of 16x16 MCUs (4:2:0: four 8x8 Y blocks + one Cb + one Cr = 6 blocks/MCU).
    mcus_x = (w + 15) // 16
    mcus_y = (h + 15) // 16
    total_mcus = mcus_x * mcus_y

    bw = _BitWriter()
    # MCU 0: set DC for Y (block 0), then 3 zero-diff Y blocks, Cb, Cr.
    yb, yl = _dc_bits(y_val)
    bw.write(yb, yl)
    bw.write(0b00, 2)  # EOB
    for _ in range(3):
        bw.write(0b0000, 4)  # DC diff 0 (00) + AC EOB (00)
    cbb, cbl = _dc_bits(cb_val)
    bw.write(cbb, cbl)
    bw.write(0b00, 2)
    crb, crl = _dc_bits(cr_val)
    bw.write(crb, crl)
    bw.write(0b00, 2)

    # Every subsequent MCU is 6 blocks of (DC diff=0 [00] + AC EOB [00]) = 24 zero bits (3 zero bytes)!
    rem_mcus = total_mcus - 1
    if rem_mcus > 0:
        # Align bit buffer to byte boundary first so we can bulk-append 0x00 bytes!
        rem_bits = rem_mcus * 24
        if bw.nbits:
            need = 8 - bw.nbits
            take = min(need, rem_bits)
            bw.write(0, take)
            rem_bits -= take
        full_bytes = rem_bits // 8
        tail_bits = rem_bits % 8
        if full_bytes:
            bw.buf.extend(b"\x00" * full_bytes)
        if tail_bits:
            bw.write(0, tail_bits)

    scan = bw.finish()

    out = bytearray()
    out += b"\xff\xd8"  # SOI
    # APP0 JFIF
    out += b"\xff\xe0" + struct.pack(">H", 16) + b"JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"
    # DQT (table 0, 8-bit)
    out += b"\xff\xdb" + struct.pack(">HB", 67, 0) + qtable
    # SOF0 (baseline DCT, 8-bit, H, W, 3 components: Y 2x2, Cb 1x1, Cr 1x1)
    out += b"\xff\xc0" + struct.pack(">HBHHB", 17, 8, h, w, 3)
    out += bytes([1, 0x22, 0, 2, 0x11, 0, 3, 0x11, 0])
    # DHT DC table 0
    out += b"\xff\xc4" + struct.pack(">HB", 19 + len(_DC_VALS), 0x00) + _DC_BITS + _DC_VALS
    # DHT AC table 0
    out += b"\xff\xc4" + struct.pack(">HB", 19 + len(_AC_VALS), 0x10) + _AC_BITS + _AC_VALS
    # SOS
    out += b"\xff\xda" + struct.pack(">HB", 12, 3)
    out += bytes([1, 0x00, 2, 0x00, 3, 0x00, 0, 63, 0])
    out += scan
    out += b"\xff\xd9"  # EOI

    res = bytes(out)
    if len(_JPEG_CACHE) > 32:
        _JPEG_CACHE.clear()
    _JPEG_CACHE[key] = res
    return res


# Minimal synthetic Annex B H.264 access unit (SPS + PPS + IDR slice) for optional h264 stream testing.
_SYNTHETIC_H264_KEYFRAME = (
    b"\x00\x00\x00\x01\x67\x42\xc0\x1e\xd9\x00\xa0\x47\xfe\xc8"
    b"\x00\x00\x00\x01\x68\xce\x38\x80"
    b"\x00\x00\x00\x01\x65\x88\x84\x00\x10\xff\xfe\xf6\xf0\xfe\x05\x36\x56\x04\x50\x96\x7b"
)
_SYNTHETIC_H264_DELTA = b"\x00\x00\x00\x01\x41\x9a\x24\x6c\x41\xff\xff\xfc\x00"


# ------------------------------------------------------------------ safe zip helpers

def _safe_zip_member(name):
    if not name or "\x00" in name:
        return None
    if name.startswith(("/", "\\")) or re.match(r"^[A-Za-z]:", name):
        return None
    parts = [p for p in name.replace("\\", "/").split("/") if p not in ("", ".")]
    if any(p == ".." for p in parts):
        return None
    return "/".join(parts)


def pack_container_zip(container_dir, dest_path):
    """Packs Documents/, Library/ (excluding Caches/), and tmp/ atomically into a ZIP."""
    dest_abs = os.path.abspath(dest_path)
    os.makedirs(os.path.dirname(dest_abs) or ".", exist_ok=True)
    tmp_path = f"{dest_abs}.tmp-{os.getpid()}-{int(time.time() * 1000)}"
    root_real = os.path.realpath(container_dir)
    try:
        with zipfile.ZipFile(tmp_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for top in ("Documents", "Library", "tmp"):
                top_dir = os.path.join(container_dir, top)
                if not os.path.isdir(top_dir):
                    continue
                for dirpath, dirnames, filenames in os.walk(top_dir, followlinks=False):
                    rel_dir = os.path.relpath(dirpath, container_dir).replace(os.sep, "/")
                    if rel_dir == "Library":
                        dirnames[:] = [d for d in dirnames if d != "Caches"]
                    dirnames[:] = [d for d in dirnames if not os.path.islink(os.path.join(dirpath, d))]
                    for fn in filenames:
                        full = os.path.join(dirpath, fn)
                        if os.path.islink(full):
                            target = os.path.realpath(full)
                            if not (target == root_real or target.startswith(root_real + os.sep)):
                                continue
                            continue
                        if not os.path.isfile(full):
                            continue
                        arc = os.path.relpath(full, container_dir).replace(os.sep, "/")
                        zf.write(full, arc)
        os.replace(tmp_path, dest_abs)
        return os.path.getsize(dest_abs)
    except Exception:
        try:
            if os.path.exists(tmp_path):
                os.unlink(tmp_path)
        except OSError:
            pass
        raise


def unpack_container_zip(src_path, container_dir):
    """Validates ZIP entries against zip-slip/symlinks and unpacks into container_dir."""
    if not os.path.isfile(src_path):
        raise ValueError(f"file not found: {src_path}")
    with zipfile.ZipFile(src_path, "r") as zf:
        entries = []
        for info in zf.infolist():
            mode = (info.external_attr >> 16) & 0o170000
            if mode == 0o120000:
                raise ValueError(f"symlink entry refused: {info.filename}")
            safe = _safe_zip_member(info.filename)
            if safe is None:
                raise ValueError(f"unsafe zip entry: {info.filename}")
            if safe:
                entries.append((info, safe))
        # Clear old container contents after full validation.
        for top in ("Documents", "Library", "tmp"):
            p = os.path.join(container_dir, top)
            if os.path.isdir(p):
                shutil.rmtree(p)
            os.makedirs(p, exist_ok=True)
        root_real = os.path.realpath(container_dir)
        for info, safe in entries:
            dest = os.path.realpath(os.path.join(container_dir, safe))
            if not (dest == root_real or dest.startswith(root_real + os.sep)):
                raise ValueError(f"path escape refused: {info.filename}")
            if info.is_dir():
                os.makedirs(dest, exist_ok=True)
            else:
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                with zf.open(info, "r") as src, open(dest, "wb") as dst:
                    shutil.copyfileobj(src, dst)


# ------------------------------------------------------------------ mock runner state

def _escape_node_val(s):
    return str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r")


def _one_line(s):
    return re.sub(r"[\r\n]+", "; ", str(s)).strip()


class StreamSubscriber:
    def __init__(self, conn, codec, quality, kbps, bars, still):
        self.conn = conn
        self.codec = codec  # "jpeg" or "h264"
        self.quality = quality
        self.kbps = kbps
        self.initial_kbps = kbps
        self.bars = bars
        self.still = still
        self.view_w = 0
        self.view_h = 0
        self.pace_ms = 0
        self.needs_frame = True
        self.want_key = True
        self.closed = False
        self.last_version = -1
        self.still_sent_version = -1
        self.cv = threading.Condition()


class MockIosRunner:
    def __init__(self, target, args, meta):
        self.target = os.path.abspath(target)
        self.args = args
        self.meta = meta
        self.bundle_id = meta["bundleId"]
        self.display_name = meta["displayName"]
        self.backend = args.ios_backend if args.ios_backend != "auto" else meta["recommendedBackend"]
        if self.backend not in ("coresim", "uikitmac"):
            self.backend = "mock"
        self.profile = args.ios_profile or "diet"

        dev_arg = args.ios_device or args.device or "iPhone 16"
        self.device_name = dev_arg
        self.width, self.height, self.scale = parse_device_spec(dev_arg)
        self.orientation = "portrait" if self.height >= self.width else "landscape"
        self.appearance = args.appearance or "light"
        self.locale = args.locale or "en-US"
        self.timezone = args.timezone or "UTC"
        self.fontscale = 1.0
        self.location = args.location or "none"
        self.biometrics = args.biometrics or "enrolled"
        self.permissions = {}
        self.clipboard = ""
        self.maxfps = max(1, min(120, args.max_fps or 60))
        self.animscale = 1.0
        self.vsync = "off"
        self.window_state = "headless" if args.headless else (args.window or "front")
        self.backgrounded = False
        self.locked = False
        self.logcat_on = False
        self.net_profile = "offline" if args.no_network else "online"
        self.net_proxy = args.ios_net_proxy or ""
        self.ca_cert = args.ios_ca_cert or ""
        self.opened_url = ""
        self.cursor_mode = "off"

        # Interactive mock UI state
        self.screen = "MainViewController"
        self.counter = 0
        self.input_text = ""
        self.last_tap = None
        self.last_touch_down = None
        self.frame_version = 1
        self.frames_sent = 1
        self.started_at = time.monotonic()

        # Write lease & events (for mcp.py and ctl.py)
        self.lease_id = None
        self.lease_owner = None
        self.events_on = False
        self.event_seq = 0
        self.events = []

        # State & data container
        self.state_dir = args.state or os.environ.get("APKSIM_STATE") or os.environ.get("APKSIM_HOME") or ""
        self.temp_container = False
        self.discovery_dir = None
        slot_prefix = args.data_slots or "default"
        slot_name = f"{slot_prefix}-0" if args.data_slots else "default"
        if self.state_dir:
            self.data_dir = os.path.join(self.state_dir, "cache", "data", self.bundle_id, slot_name)
        else:
            self.data_dir = tempfile.mkdtemp(prefix="apksim-ios-mock-data-")
            self.temp_container = True
        if args.fresh and os.path.isdir(self.data_dir):
            shutil.rmtree(self.data_dir, ignore_errors=True)
        for sub in ("Documents", "Library", "Library/Caches", "tmp"):
            os.makedirs(os.path.join(self.data_dir, sub), exist_ok=True)
        st_file = os.path.join(self.data_dir, "Documents", "mock_state.json")
        if not args.fresh and os.path.isfile(st_file):
            try:
                with open(st_file, "r", encoding="utf-8") as f:
                    st = json.load(f)
                if isinstance(st, dict):
                    self.counter = int(st.get("counter", self.counter))
                    self.input_text = str(st.get("text", self.input_text))
            except Exception:
                self._save_state_file()
        else:
            self._save_state_file()

        # Auth token
        self.auth_token = None
        if args.control_token_file:
            with open(args.control_token_file, "rb") as f:
                self.auth_token = f.read().strip()
            if len(self.auth_token) < 16 or len(self.auth_token.split()) != 1:
                sys.exit(f"[apksim] control token in {args.control_token_file} must be at least 16 characters, with no spaces")

        self.lock = threading.RLock()
        self.subscribers = []
        self.watch_sockets = []
        self.running = True
        self.exit_reason = "quit command"
        self.server_sock = None
        self.port = 0

    def _save_state_file(self):
        path = os.path.join(self.data_dir, "Documents", "mock_state.json")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"bundleId": self.bundle_id, "counter": self.counter, "text": self.input_text}, f)

    def _netprobe(self, url):
        """Sends an HTTP/HTTPS GET through --ios-net-proxy trusting --ios-ca-cert (for E2E proxy tests)."""
        parsed = urllib.parse.urlsplit(url)
        scheme = parsed.scheme.lower()
        if scheme not in ("http", "https") or not parsed.hostname:
            return "error: netprobe requires http:// or https:// URL"
        target_host = parsed.hostname
        target_port = parsed.port or (443 if scheme == "https" else 80)
        path_q = (parsed.path or "/") + (f"?{parsed.query}" if parsed.query else "")
        netloc = f"{target_host}:{target_port}" if parsed.port else target_host

        proxy_host = None
        proxy_port = None
        if self.net_proxy:
            p = urllib.parse.urlsplit("http://" + self.net_proxy)
            proxy_host = p.hostname
            proxy_port = p.port

        conn = None
        try:
            if scheme == "https":
                ctx = ssl.create_default_context(cafile=self.ca_cert) if (self.ca_cert and os.path.isfile(self.ca_cert)) else ssl.create_default_context()
                if proxy_host and proxy_port:
                    conn = http.client.HTTPSConnection(proxy_host, proxy_port, timeout=10, context=ctx)
                    conn.set_tunnel(target_host, target_port)
                    conn.request("GET", path_q, headers={"Host": netloc, "Connection": "close"})
                else:
                    conn = http.client.HTTPSConnection(target_host, target_port, timeout=10, context=ctx)
                    conn.request("GET", path_q, headers={"Host": netloc, "Connection": "close"})
            else:
                if proxy_host and proxy_port:
                    conn = http.client.HTTPConnection(proxy_host, proxy_port, timeout=10)
                    conn.request("GET", url, headers={"Host": netloc, "Connection": "close"})
                else:
                    conn = http.client.HTTPConnection(target_host, target_port, timeout=10)
                    conn.request("GET", path_q, headers={"Host": netloc, "Connection": "close"})
            resp = conn.getresponse()
            body = resp.read().decode("utf-8", errors="replace")
            headers = {k.lower(): v for k, v in resp.getheaders()}
            return json.dumps({"status": resp.status, "headers": headers, "body": body}, separators=(",", ":"))
        except OSError as e:
            msg = str(e)
            # Surface HTTP proxy CONNECT rejection status (e.g. 503 Service Unavailable, 403 Forbidden)
            m = re.search(r"Tunnel connection failed:\s*(\d{3})", msg)
            if m:
                return json.dumps({"status": int(m.group(1)), "error": msg}, separators=(",", ":"))
            return f"error: netprobe failed: {msg}"
        except Exception as e:
            return f"error: netprobe failed: {e}"
        finally:
            if conn is not None:
                try:
                    conn.close()
                except Exception:
                    pass

    def _record_event(self, kind, detail):
        if not self.events_on:
            return
        self.event_seq += 1
        self.events.append({
            "seq": self.event_seq,
            "timeMs": int(time.time() * 1000),
            "kind": kind,
            "detail": detail,
        })
        if len(self.events) > 128:
            self.events = self.events[-128:]

    def _bump_frame(self, reason=None):
        self.frame_version += 1
        self.frames_sent += 1
        for sub in list(self.subscribers):
            with sub.cv:
                sub.needs_frame = True
                sub.cv.notify_all()
        if self.logcat_on and reason:
            print(f"[ios] {self.bundle_id}: {reason}", file=sys.stderr, flush=True)

    def _mock_nodes(self):
        """Returns simulated UI nodes in full device pixel coordinates."""
        w, h = self.width, self.height
        nodes = [
            {
                "id": "n1",
                "cls": "UILabel",
                "resId": "title_label",
                "bounds": (40, 120, w - 40, 210),
                "text": self.display_name,
                "desc": self.display_name,
                "hint": "",
                "role": "StaticText",
                "clickable": False,
                "field": False,
                "actions": [],
            },
            {
                "id": "n2",
                "cls": "UILabel",
                "resId": "counter_label",
                "bounds": (40, 240, w - 40, 320),
                "text": f"Count: {self.counter}",
                "desc": f"Count: {self.counter}",
                "hint": "",
                "role": "StaticText",
                "clickable": False,
                "field": False,
                "actions": [],
            },
            {
                "id": "n3",
                "cls": "UIButton",
                "resId": "increment_button",
                "bounds": (40, 360, w - 40, 480),
                "text": "Increment",
                "desc": "Increment counter",
                "hint": "",
                "role": "Button",
                "clickable": True,
                "field": False,
                "actions": ["click"],
            },
            {
                "id": "n4",
                "cls": "UITextField",
                "resId": "note_field",
                "bounds": (40, 520, w - 40, 620),
                "text": self.input_text,
                "desc": "",
                "hint": "Enter note",
                "role": "TextField",
                "clickable": True,
                "field": True,
                "actions": ["click", "set_text"],
            },
            {
                "id": "n5",
                "cls": "UIButton",
                "resId": "details_button",
                "bounds": (40, 660, w - 40, 760),
                "text": "Details" if self.screen == "MainViewController" else "Back Home",
                "desc": "Navigate",
                "hint": "",
                "role": "Button",
                "clickable": True,
                "field": False,
                "actions": ["click"],
            },
        ]
        if self.opened_url:
            nodes.append({
                "id": "n6",
                "cls": "UILabel",
                "resId": "deeplink_label",
                "bounds": (40, 800, w - 40, 880),
                "text": f"URL: {self.opened_url}",
                "desc": self.opened_url,
                "hint": "",
                "role": "StaticText",
                "clickable": False,
                "field": False,
                "actions": [],
            })
        return nodes

    def _format_nodes(self, tree_mode=False):
        nodes = self._mock_nodes()
        if tree_mode:
            recs = [f"0\tUIWindow\troot\tv\t0,0,{self.width},{self.height}\t\t\t"]
            for n in nodes:
                l, t, r, b = n["bounds"]
                flags = "v" + ("c" if n["clickable"] else "") + ("e" if n["field"] else "")
                recs.append(f"1\t{n['cls']}\t{n['resId']}\t{flags}\t{l},{t},{r},{b}\t{n['text']}\t{n['desc']}\t{n['hint']}")
            return "\x1e".join(recs)
        parts = []
        for n in nodes:
            l, t, r, b = n["bounds"]
            flags = []
            if n["field"]:
                flags.append("field")
            if n["clickable"]:
                flags.append("clickable")
            attrs = []
            if n["text"]:
                attrs.append(f'text="{_escape_node_val(n["text"])}"')
            if n["hint"]:
                attrs.append(f'hint="{_escape_node_val(n["hint"])}"')
            if n["desc"] and n["desc"] != n["text"]:
                attrs.append(f'desc="{_escape_node_val(n["desc"])}"')
            if n["resId"]:
                attrs.append(f'id="{_escape_node_val(n["resId"])}"')
            if n["role"]:
                attrs.append(f'role="{_escape_node_val(n["role"])}"')
            if n["actions"]:
                attrs.append(f'actions="{",".join(n["actions"])}"')
            seg = f"[{l},{t},{r},{b}]"
            if flags:
                seg += " " + " ".join(flags)
            if attrs:
                seg += " " + " ".join(attrs)
            parts.append(seg)
        return "; ".join(parts)

    def _format_viewtree_lines(self):
        lines = [f"UIWindow ({self.bundle_id}) [0,0 {self.width}x{self.height}]"]
        for n in self._mock_nodes():
            l, t, r, b = n["bounds"]
            extra = []
            if n["text"]:
                extra.append(f'text="{n["text"]}"')
            if n["clickable"]:
                extra.append("clickable")
            lines.append(f"  {n['cls']} #{n['resId']} [{l},{t} {r - l}x{b - t}]" + (" " + " ".join(extra) if extra else ""))
        return lines

    def _handle_tap_at(self, x, y):
        self.last_tap = (x, y)
        for n in self._mock_nodes():
            l, t, r, b = n["bounds"]
            if l <= x <= r and t <= y <= b:
                if n["resId"] == "increment_button":
                    self.counter += 1
                    self._save_state_file()
                    self._bump_frame(f"tapped Increment -> {self.counter}")
                    return
                if n["resId"] == "details_button":
                    self.screen = "DetailsViewController" if self.screen == "MainViewController" else "MainViewController"
                    self._record_event("activity", f"{self.bundle_id}.{self.screen}")
                    self._bump_frame(f"navigated to {self.screen}")
                    return
        self._bump_frame(f"tap {x},{y}")

    def _colors(self):
        if self.appearance == "dark":
            bg = (22, 24, 30)
            ac = (64 + (self.counter * 17) % 140, 96, 210)
        else:
            bg = (244, 245, 248)
            ac = (30, 120 + (self.counter * 19) % 120, 220)
        return bg, ac

    def _viewport_dims(self, sub):
        dev_w, dev_h = self.width, self.height
        if sub.view_w <= 0 or sub.view_h <= 0:
            return dev_w, dev_h, dev_w, dev_h
        f = min(sub.view_w / dev_w, sub.view_h / dev_h)
        if f <= 0:
            return dev_w, dev_h, dev_w, dev_h
        k = min(16, int(1.05 / f))
        if k < 2 or dev_w // k < 2 or dev_h // k < 2:
            return dev_w, dev_h, dev_w, dev_h
        enc_w = (dev_w // k) & ~1
        enc_h = (dev_h // k) & ~1
        header_w = enc_w | (dev_w << 16)
        header_h = enc_h | (dev_h << 16)
        return enc_w, enc_h, header_w, header_h

    def _send_stream_frame(self, sub, force_still=False):
        with self.lock, sub.cv:
            enc_w, enc_h, header_w, header_h = self._viewport_dims(sub)
            bg, ac = self._colors()
            ver = self.frame_version
            codec = sub.codec
            want_key = sub.want_key
            sub.last_version = ver
            if force_still:
                sub.still_sent_version = ver
            else:
                sub.want_key = False
                sub.needs_frame = False

        t0 = time.monotonic_ns()
        if force_still:
            ew, eh = enc_w & ~1, enc_h & ~1
            payload = b"\x02" + encode_rgb_png(ew, eh, bg, ac)
        elif codec == "h264":
            flag = b"\x01" if want_key else b"\x00"
            payload = flag + (_SYNTHETIC_H264_KEYFRAME if want_key else _SYNTHETIC_H264_DELTA)
        else:
            payload = encode_solid_jpeg(enc_w, enc_h, bg if self.counter % 2 == 0 else ac)
        enc_us = max(1, (time.monotonic_ns() - t0) // 1000)
        present_us = int(time.time() * 1_000_000)
        packet = struct.pack(">IIIQI", 20 + len(payload), header_w, header_h, present_us, enc_us) + payload
        sub.conn.sendall(packet)
        with self.lock:
            self.frames_sent += 1

    def _serve_stream(self, sock, rfile, args):
        tokens = list(args)
        bars = False
        if len(tokens) > 1 and tokens[-1] == "bars":
            bars = True
            tokens.pop()
        still = False
        if len(tokens) > 4 and tokens[-1] == "still":
            still = True
            tokens.pop()
        try:
            quality = max(10, min(100, int(tokens[1]))) if len(tokens) > 1 else 80
        except ValueError:
            quality = 80
        asked = tokens[2] if len(tokens) > 2 else None
        try:
            kbps = max(100, min(100000, int(tokens[3]))) if len(tokens) > 3 else 4000
        except ValueError:
            kbps = 4000

        # Pick codec: jpeg by default; optional synthetic h264 when APKSIM_IOS_MOCK_CODEC=h264
        allow_h264 = os.environ.get("APKSIM_IOS_MOCK_CODEC", "").lower() == "h264"
        chosen = "jpeg"
        if asked:
            for part in asked.split(","):
                c = part.strip().lower()
                if c == "h264" and allow_h264:
                    chosen = "h264"
                    break
                if c == "jpeg":
                    chosen = "jpeg"
                    break
        reply = f"ok stream {chosen}\n" if asked is not None else "ok stream\n"
        sock.sendall(reply.encode("ascii"))

        sub = StreamSubscriber(sock, chosen, quality, kbps, bars, still and chosen != "jpeg")
        with self.lock:
            self.subscribers.append(sub)

        def reader():
            try:
                while not sub.closed and self.running:
                    line = rfile.readline()
                    if not line:
                        break
                    cmd = line.strip()
                    if not cmd:
                        continue
                    parts = cmd.split()
                    with sub.cv:
                        if parts[0] == "key":
                            sub.want_key = True
                            sub.needs_frame = True
                            sub.cv.notify_all()
                        elif parts[0] == "pace" and len(parts) >= 2:
                            try:
                                sub.pace_ms = max(0, min(1000, int(parts[1])))
                            except ValueError:
                                pass
                        elif parts[0] == "bitrate" and len(parts) >= 2:
                            try:
                                v = int(parts[1])
                                sub.kbps = sub.initial_kbps if v <= 0 else max(100, min(100000, v))
                            except ValueError:
                                pass
                        elif parts[0] == "viewport" and len(parts) >= 3:
                            try:
                                vw = max(0, min(16384, int(parts[1])))
                                vh = max(0, min(16384, int(parts[2])))
                                if vw != sub.view_w or vh != sub.view_h:
                                    sub.view_w = vw
                                    sub.view_h = vh
                                    sub.want_key = True
                                    sub.needs_frame = True
                                    sub.cv.notify_all()
                            except ValueError:
                                pass
            except OSError:
                pass
            finally:
                with sub.cv:
                    sub.closed = True
                    sub.cv.notify_all()

        rt = threading.Thread(target=reader, daemon=True)
        rt.start()

        try:
            while self.running:
                do_frame = False
                do_still = False
                with sub.cv:
                    while not sub.closed and self.running and not sub.needs_frame:
                        if sub.still and sub.still_sent_version != sub.last_version and sub.last_version >= 0:
                            sub.cv.wait(0.08)
                            if not sub.needs_frame and not sub.closed and self.running:
                                do_still = True
                                break
                        else:
                            sub.cv.wait(0.5)
                    if sub.closed or not self.running:
                        break
                    if sub.needs_frame:
                        do_frame = True
                if do_frame:
                    self._send_stream_frame(sub, force_still=False)
                    if sub.pace_ms > 0:
                        time.sleep(sub.pace_ms / 1000.0)
                elif do_still:
                    self._send_stream_frame(sub, force_still=True)
        except OSError:
            pass
        finally:
            with sub.cv:
                sub.closed = True
                sub.cv.notify_all()
            with self.lock:
                if sub in self.subscribers:
                    self.subscribers.remove(sub)

    def _serve_watch(self, sock, rfile, ok_line):
        sock.sendall((ok_line + "\n").encode("ascii"))
        with self.lock:
            self.watch_sockets.append(sock)
        try:
            while self.running:
                data = rfile.readline()
                if not data:
                    break
        except OSError:
            pass
        finally:
            with self.lock:
                if sock in self.watch_sockets:
                    self.watch_sockets.remove(sock)

    def _handle_command(self, line, client_id):
        stripped = line.strip()
        if not stripped:
            return "ok"
        parts = stripped.split()
        verb = parts[0]
        if NATIVE_VERBS and verb in MOCK_ONLY_VERBS:
            return f"unknown command: {verb}"

        with self.lock:
            # Write-lease management
            if verb == "claim":
                sub = parts[1] if len(parts) > 1 else "acquire"
                if sub == "status":
                    if self.lease_id is None:
                        return "free"
                    return "owned" if self.lease_owner == client_id else "busy"
                if sub == "release":
                    if self.lease_owner == client_id or self.lease_id is None:
                        self.lease_id = None
                        self.lease_owner = None
                        return "ok"
                    return "error: write lease held by another client"
                if sub == "use" and len(parts) >= 3:
                    if self.lease_id == parts[2]:
                        self.lease_owner = client_id
                        return "ok"
                    return "error: unknown write lease"
                if sub == "--force" or self.lease_id is None or self.lease_owner == client_id:
                    self.lease_id = hashlib.sha256(f"{os.getpid()}:{time.time_ns()}".encode()).hexdigest()[:16]
                    self.lease_owner = client_id
                    return f"ok {self.lease_id}"
                return "error: write lease held by another client (use claim --force)"

            read_only = {"ping", "stats", "display", "config", "activity", "nodes", "viewtree", "ui-tree", "ui",
                         "shot", "events", "settle", "netprobe"}
            is_ro = verb in read_only or (verb == "clipboard" and len(parts) == 1)
            if self.lease_id is not None and self.lease_owner != client_id and not is_ro:
                return "error: write lease held by another client (use claim --force)"

        if verb == "netprobe":
            if len(parts) < 2:
                return "error: usage: netprobe URL"
            return self._netprobe(stripped.split(None, 1)[1].strip())

        with self.lock:
            if verb == "ping":
                return "pong"
            if verb == "stats":
                cpu_ms = int((time.monotonic() - self.started_at) * 1000)
                return (
                    f"frames={self.frames_sent} heapUsedMb=42 footprintMb=48 cpuMs={cpu_ms} "
                    f"pid={os.getpid()} data={self.data_dir} width={self.width} height={self.height} "
                    f"platform=ios backend={self.backend} bundleId={self.bundle_id}"
                )
            if verb == "display":
                return f"{self.width}x{self.height} @{self.scale}x"
            if verb == "config":
                return (
                    f"mBounds=Rect(0, 0 - {self.width}, {self.height}) appearance={self.appearance} "
                    f"locale={self.locale} fontScale={self.fontscale} orientation={self.orientation}"
                )
            if verb == "activity":
                # The native runners name the top view controller's class.
                return self.screen if NATIVE_VERBS else f"{self.bundle_id}.{self.screen}"
            if verb == "redraw":
                self._bump_frame("redraw")
                return "ok"
            if verb == "settle":
                if self.backgrounded or self.locked:
                    return "settled (app in background)"
                return "settled"
            if verb == "restart":
                if NATIVE_VERBS and self.backend == "uikitmac":
                    return ("error: uikitmac cannot relaunch the app and keep its connections: quit, then launch it "
                            "again on the same data slot")
                self.screen = "MainViewController"
                self.backgrounded = False
                self.locked = False
                if len(parts) > 1:
                    self.opened_url = stripped.split(None, 1)[1]
                self._bump_frame("restart")
                return "ok"
            if verb == "quit":
                if len(parts) > 1 and parts[1] != "fast":
                    self.exit_reason = stripped.split(None, 1)[1]
                self.running = False
                for sub in list(self.subscribers):
                    with sub.cv:
                        sub.closed = True
                        sub.cv.notify_all()
                return "ok"

            # Input synthesis
            if verb == "tap" and len(parts) >= 3:
                try:
                    x, y = int(float(parts[1])), int(float(parts[2]))
                except ValueError:
                    return "error: usage: tap X Y"
                self._handle_tap_at(x, y)
                return "ok"
            if verb == "touch" and len(parts) >= 4:
                action = parts[1]
                try:
                    x, y = int(float(parts[2])), int(float(parts[3]))
                except ValueError:
                    return "error: usage: touch down|move|up|cancel X Y"
                if action == "down":
                    self.last_touch_down = (x, y)
                elif action == "up":
                    if self.last_touch_down is not None:
                        dx = abs(x - self.last_touch_down[0])
                        dy = abs(y - self.last_touch_down[1])
                        if dx <= 24 and dy <= 24:
                            self._handle_tap_at(x, y)
                        else:
                            self._bump_frame(f"touch drag to {x},{y}")
                    self.last_touch_down = None
                elif action == "cancel":
                    self.last_touch_down = None
                return "ok"
            if verb in ("swipe", "drag") and len(parts) >= 5:
                self._bump_frame(verb)
                return "ok"
            if verb == "pinch" and len(parts) >= 5:
                self._bump_frame("pinch")
                return "ok"
            if verb == "wheel" and len(parts) >= 4:
                self._bump_frame("wheel")
                return "ok"
            if verb == "type":
                text = stripped[5:] if stripped.startswith("type ") else ""
                self.input_text += text
                self._save_state_file()
                self._bump_frame(f"type ({len(text)} chars)")
                return "ok"
            if verb == "key" and len(parts) >= 2:
                kname = parts[1].upper()
                count = 1
                if len(parts) >= 3 and parts[2].isdigit():
                    count = max(1, min(50, int(parts[2])))
                if kname in ("DEL", "BACKSPACE"):
                    self.input_text = self.input_text[:-count]
                elif kname == "SPACE":
                    self.input_text += " " * count
                self._save_state_file()
                self._bump_frame(f"key {kname}")
                return "ok"
            if verb == "home":
                self.backgrounded = True
                self._record_event("home", "background")
                self._bump_frame("home")
                return "ok"
            if verb == "resume":
                self.backgrounded = False
                self.locked = False
                self._record_event("resume", f"{self.bundle_id}.{self.screen}")
                self._bump_frame("resume")
                return "ok"
            if verb == "lock":
                self.locked = True
                self._record_event("lock", "locked")
                self._bump_frame("lock")
                return "ok"
            if verb == "unlock":
                self.locked = False
                self._record_event("unlock", "unlocked")
                self._bump_frame("unlock")
                return "ok"
            if verb == "back":
                if self.screen != "MainViewController":
                    self.screen = "MainViewController"
                    self._record_event("activity", f"{self.bundle_id}.{self.screen}")
                self._bump_frame("back")
                return "ok"

            # Screenshots & UI hierarchy
            if verb == "shot":
                rest = stripped.split(None, 1)[1:]
                if rest and parts[1] == "--display":
                    rest = rest[0].split(None, 1)[1:]
                if not rest:
                    return "error: usage: shot [--display] FILE.png"
                out_path = rest[0]
                bg, ac = self._colors()
                try:
                    os.makedirs(os.path.dirname(os.path.abspath(out_path)) or ".", exist_ok=True)
                    with open(out_path, "wb") as f:
                        f.write(encode_rgb_png(self.width, self.height, bg, ac))
                    return "ok"
                except OSError as e:
                    return f"error: {e}"
            if verb == "viewtree":
                lines = self._format_viewtree_lines()
                if len(parts) >= 2:
                    out_path = stripped.split(None, 1)[1]
                    try:
                        os.makedirs(os.path.dirname(os.path.abspath(out_path)) or ".", exist_ok=True)
                        with open(out_path, "w", encoding="utf-8") as f:
                            f.write("\n".join(lines) + "\n")
                        return f"ok, {len(lines)} lines in {out_path}"
                    except OSError as e:
                        return f"error: {e}"
                return "; ".join(lines)
            if verb == "nodes":
                tree_mode = len(parts) > 1 and parts[1] == "tree"
                return self._format_nodes(tree_mode=tree_mode)
            if verb == "ui-tree":
                return f"{self.bundle_id}.{self.screen}\x1d{self._format_nodes(tree_mode=True)}"
            if verb == "ui":
                sub = parts[1] if len(parts) > 1 else "tree"
                nodes = self._mock_nodes()
                if sub == "tree":
                    children = [
                        {
                            "id": n["id"],
                            "type": "uikit",
                            "class": n["cls"],
                            "resId": n["resId"],
                            "text": n["text"],
                            "desc": n["desc"],
                            "bounds": list(n["bounds"]),
                            "clickable": n["clickable"],
                            "enabled": True,
                            "children": [],
                        }
                        for n in nodes
                    ]
                    payload = {
                        "activity": f"{self.bundle_id}.{self.screen}",
                        "nodes": len(children) + 1,
                        "compose": {"names": "off", "recompositions": "off"},
                        "windows": [{
                            "id": "w0",
                            "type": "window",
                            "class": "UIWindow",
                            "bounds": [0, 0, self.width, self.height],
                            "children": children,
                        }],
                    }
                    return json.dumps(payload, separators=(",", ":"))
                if sub == "find":
                    matched = [
                        {
                            "id": n["id"],
                            "text": n["text"],
                            "desc": n["desc"],
                            "hint": n["hint"],
                            "resId": n["resId"],
                            "role": n["role"],
                            "actions": n["actions"],
                            "bounds": list(n["bounds"]),
                        }
                        for n in nodes
                    ]
                    return json.dumps({"count": len(matched), "nodes": matched}, separators=(",", ":"))
                return "error: unsupported ui subcommand"
            if verb == "tap-text":
                query = stripped[len("tap-text"):].strip()
                if not query:
                    return "error: usage: tap-text TEXT"
                q = query.lower()
                nodes = self._mock_nodes()
                hit = next((n for n in nodes if (n["text"].lower() == q or n["desc"].lower() == q)), None)
                if hit is None:
                    hit = next((n for n in nodes if (q in n["text"].lower() or q in n["desc"].lower() or q in n["hint"].lower())), None)
                if hit is None:
                    return f"not found: {query}"
                l, t, r, b = hit["bounds"]
                cx, cy = (l + r) // 2, (t + b) // 2
                self._handle_tap_at(cx, cy)
                return f"tapped {cx},{cy}"

            # Device, simulator & network controls
            if verb == "appearance":
                if len(parts) == 1:
                    return self.appearance
                val = parts[1].lower()
                if val == "toggle":
                    self.appearance = "light" if self.appearance == "dark" else "dark"
                elif val in ("dark", "light"):
                    self.appearance = val
                else:
                    return f"error: invalid appearance: {val}"
                self._bump_frame(f"appearance {self.appearance}")
                return "ok"
            if verb == "locale":
                if len(parts) == 1:
                    return self.locale
                self.locale = parts[1]
                self._bump_frame(f"locale {self.locale}")
                return "ok"
            if verb == "timezone":
                if len(parts) == 1:
                    return self.timezone
                self.timezone = parts[1]
                return "ok"
            if verb == "location":
                if len(parts) == 1:
                    return self.location
                self.location = " ".join(parts[1:])
                return "ok"
            if verb == "open" and len(parts) >= 2:
                self.opened_url = stripped.split(None, 1)[1]
                self._bump_frame(f"open {self.opened_url}")
                return "ok"
            if verb == "permission":
                if len(parts) == 1:
                    return "none"
                act = parts[1].lower()
                if act in ("allow", "deny", "reset"):
                    if act == "reset":
                        self.permissions.clear()
                    else:
                        self.permissions["*"] = act
                    return "ok"
                if act in ("grant", "revoke") and len(parts) >= 3:
                    self.permissions[parts[2]] = act
                    return "ok"
                return "error: usage: permission allow|deny|grant NAME|revoke NAME|reset"
            if verb == "biometrics":
                if len(parts) == 1:
                    return self.biometrics
                act = parts[1].lower()
                if act in ("enroll", "unenroll", "match", "nomatch", "cancel"):
                    self.biometrics = act
                    self._record_event("biometrics", act)
                    self._bump_frame(f"biometrics {act}")
                    return "ok"
                return f"error: invalid biometrics action: {act}"
            if verb == "clipboard":
                if len(parts) == 1:
                    return _one_line(self.clipboard)
                if parts[1] == "set":
                    self.clipboard = stripped.split(None, 2)[2] if len(parts) > 2 else ""
                    return "ok"
                return "error: usage: clipboard [set TEXT]"
            if verb == "rotate" and len(parts) >= 2:
                d = parts[1].lower()
                if d in ("left", "right"):
                    self.width, self.height = self.height, self.width
                    self.orientation = "landscape" if self.width > self.height else "portrait"
                elif d == "landscape":
                    if self.height > self.width:
                        self.width, self.height = self.height, self.width
                    self.orientation = "landscape"
                elif d == "portrait":
                    if self.width > self.height:
                        self.width, self.height = self.height, self.width
                    self.orientation = "portrait"
                else:
                    return f"error: invalid rotate: {d}"
                self._bump_frame(f"rotate {d}")
                return "ok"
            if verb == "device":
                if len(parts) == 1:
                    return self.device_name
                spec = stripped.split(None, 1)[1]
                self.device_name = spec
                self.width, self.height, self.scale = parse_device_spec(spec)
                self.orientation = "portrait" if self.height >= self.width else "landscape"
                self._bump_frame(f"device {spec}")
                return "ok"
            if verb == "size" and len(parts) >= 2:
                m = re.fullmatch(r"(\d+)x(\d+)", parts[1])
                if not m:
                    return "error: usage: size WxH"
                self.width = max(64, min(4096, int(m.group(1)) * self.scale))
                self.height = max(64, min(4096, int(m.group(2)) * self.scale))
                self._bump_frame(f"size {parts[1]}")
                return "ok"
            if verb == "fontscale":
                if len(parts) == 1:
                    return str(self.fontscale)
                v = parts[1]
                if v == "+":
                    self.fontscale = round(min(2.0, self.fontscale + 0.15), 2)
                elif v == "-":
                    self.fontscale = round(max(0.7, self.fontscale - 0.15), 2)
                else:
                    try:
                        self.fontscale = max(0.5, min(3.0, float(v)))
                    except ValueError:
                        return f"error: invalid fontscale: {v}"
                return "ok"
            if verb == "window":
                if len(parts) == 1:
                    return self.window_state
                self.window_state = parts[1]
                return "ok"
            if verb == "maxfps":
                if len(parts) == 1:
                    return str(self.maxfps)
                try:
                    self.maxfps = max(1, min(120, int(parts[1])))
                except ValueError:
                    return "error: usage: maxfps N"
                return "ok"
            if verb == "vsync":
                self.vsync = " ".join(parts[1:]) if len(parts) > 1 else "off"
                return "ok"
            if verb == "animscale":
                if len(parts) == 1:
                    return str(self.animscale)
                try:
                    self.animscale = 1.0 if parts[1] == "toggle" and self.animscale != 1.0 else (
                        10.0 if parts[1] == "toggle" else float(parts[1])
                    )
                except ValueError:
                    return "error: usage: animscale N"
                return "ok"
            if verb == "logcat":
                if len(parts) >= 2 and parts[1].lower() in ("on", "off"):
                    self.logcat_on = parts[1].lower() == "on"
                    return "ok"
                return "on" if self.logcat_on else "off"
            if verb == "network":
                if len(parts) == 1 or parts[1] == "status":
                    proxy = f" proxy={self.net_proxy}" if self.net_proxy else ""
                    ca = f" ca={self.ca_cert}" if self.ca_cert else ""
                    return f"profile={self.net_profile}{proxy}{ca}"
                if parts[1] == "failures":
                    return "0 failed"
                self.net_profile = " ".join(parts[1:])
                return "ok"

            # Container data handoff
            if verb == "export-data" and len(parts) >= 2:
                out_path = stripped.split(None, 1)[1]
                try:
                    nbytes = pack_container_zip(self.data_dir, out_path)
                    return f"ok {nbytes}"
                except Exception as e:
                    return f"error: export-data failed: {e}"
            if verb == "import-data" and len(parts) >= 2:
                src_path = stripped.split(None, 1)[1]
                try:
                    unpack_container_zip(src_path, self.data_dir)
                    # Reload mock state if present in imported container
                    st_file = os.path.join(self.data_dir, "Documents", "mock_state.json")
                    if os.path.isfile(st_file):
                        with open(st_file, "r", encoding="utf-8") as f:
                            st = json.load(f)
                        if isinstance(st, dict):
                            self.counter = int(st.get("counter", self.counter))
                            self.input_text = str(st.get("text", self.input_text))
                    self._bump_frame("import-data")
                    return "ok"
                except Exception as e:
                    return f"error: import-data failed: {e}"

            # MCP & crawl/snapshot helpers
            if verb == "events":
                if len(parts) >= 2 and parts[1] == "on":
                    self.events_on = True
                    self._record_event("activity", f"{self.bundle_id}.{self.screen}")
                    return "ok"
                if len(parts) >= 2 and parts[1] == "off":
                    self.events_on = False
                    self.events.clear()
                    return "ok"
                since = int(parts[1]) if len(parts) >= 2 and parts[1].isdigit() else 0
                evs = [e for e in self.events if e["seq"] > since]
                return json.dumps({"next": self.event_seq, "missed": 0, "events": evs}, separators=(",", ":"))
            if verb == "mode" and len(parts) >= 2 and parts[1] == "cursor":
                if len(parts) >= 3 and parts[2] in ("on", "off"):
                    self.cursor_mode = parts[2]
                return f"cursor {self.cursor_mode}"
            if verb in ("clock", "pick", "a11y"):
                return "ok"
            if verb == "autofill":
                return "off"
            if verb == "deps":
                return ""

            return f"unknown command: {verb}"

    def _handle_client(self, sock):
        client_id = id(sock)
        try:
            sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        except OSError:
            pass
        rfile = sock.makefile("r", encoding="utf-8", errors="replace", newline="\n")
        try:
            first = True
            while self.running:
                line = rfile.readline()
                if not line:
                    break
                raw = line.rstrip("\r\n")
                if first:
                    first = False
                    # HTTP/CSRF guard (exact Control.admit rule)
                    if re.match(r"^\s*\S+\s+\S+\s+HTTP/\d.*", raw):
                        return
                    if self.auth_token is not None:
                        if raw.startswith("auth ") and hmac.compare_digest(raw[5:].strip().encode("utf-8"), self.auth_token):
                            sock.sendall(b"ok\n")
                            continue
                        sock.sendall(
                            b"error: this control channel wants `auth TOKEN` first (--control-token-file)\n"
                        )
                        return
                    if raw == "auth" or raw.startswith("auth "):
                        sock.sendall(b"ok\n")
                        continue

                parts = raw.strip().split()
                if not parts:
                    sock.sendall(b"ok\n")
                    continue
                if parts[0] == "stream":
                    self._serve_stream(sock, rfile, parts)
                    return
                if parts[0] == "hostwatch":
                    self._serve_watch(sock, rfile, "ok hostwatch")
                    return
                if parts[0] == "netwatch":
                    sock.sendall(b"error: the network inspector is off (--network-inspect)\n")
                    return
                if parts[0] == "audiowatch":
                    sock.sendall(b"error: audio tap is off\n")
                    return

                reply = _one_line(self._handle_command(raw, client_id))
                sock.sendall((reply + "\n").encode("utf-8"))
                if not self.running:
                    break
        except OSError:
            pass
        finally:
            try:
                rfile.close()
            except OSError:
                pass
            try:
                sock.close()
            except OSError:
                pass
            with self.lock:
                if self.lease_owner == client_id:
                    self.lease_id = None
                    self.lease_owner = None

    def _write_discovery(self):
        if not self.state_dir:
            return
        d = os.path.join(self.state_dir, "tmp", str(os.getpid()))
        os.makedirs(d, mode=0o700, exist_ok=True)
        os.chmod(d, 0o700)
        self.discovery_dir = d
        with open(os.path.join(d, "control.port"), "w", encoding="utf-8") as f:
            f.write(f"{self.port}\n")
        owner = os.environ.get("APKSIM_OWNER", "")
        with open(os.path.join(d, "launch.info"), "w", encoding="utf-8") as f:
            f.write(f"apk={self.target}\n")
            f.write(f"device={self.device_name}\n")
            f.write(f"owner={owner}\n")
            f.write("platform=ios\n")
            f.write(f"backend={self.backend}\n")
            f.write(f"bundleId={self.bundle_id}\n")

    def _cleanup(self):
        if self.discovery_dir and os.path.isdir(self.discovery_dir):
            shutil.rmtree(self.discovery_dir, ignore_errors=True)
        if self.temp_container and os.path.isdir(self.data_dir):
            shutil.rmtree(self.data_dir, ignore_errors=True)
        for s in list(self.watch_sockets):
            try:
                s.close()
            except OSError:
                pass
        if self.server_sock:
            try:
                self.server_sock.close()
            except OSError:
                pass

    def run(self):
        bind_addr = self.args.control_bind or "127.0.0.1"
        req_port = 0
        if self.args.control and self.args.control != "auto":
            req_port = int(self.args.control)

        srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind((bind_addr, req_port))
        srv.listen(32)
        srv.settimeout(0.25)
        self.server_sock = srv
        self.port = srv.getsockname()[1]

        self._write_discovery()
        print(f"[apksim] data slot {self.data_dir} pid {os.getpid()}", file=sys.stderr, flush=True)
        print(f"[apksim] control port {self.port}", file=sys.stderr, flush=True)

        if self.args.shot:
            bg, ac = self._colors()
            os.makedirs(os.path.dirname(os.path.abspath(self.args.shot)) or ".", exist_ok=True)
            with open(self.args.shot, "wb") as f:
                f.write(encode_rgb_png(self.width, self.height, bg, ac))
        if self.args.exit_after_first_frame:
            self.running = False
            self.exit_reason = "exit-after-first-frame"

        deadline = time.monotonic() + self.args.timeout if self.args.timeout else None
        try:
            while self.running:
                if deadline is not None and time.monotonic() >= deadline:
                    self.exit_reason = "timeout"
                    print(f"[apksim] exit 124: {self.exit_reason}", file=sys.stderr, flush=True)
                    return 124
                try:
                    conn, _ = srv.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                t = threading.Thread(target=self._handle_client, args=(conn,), daemon=True)
                t.start()
        finally:
            self._cleanup()
        print(f"[apksim] exit 0: {self.exit_reason}", file=sys.stderr, flush=True)
        return 0


def build_parser():
    ap = argparse.ArgumentParser(prog="ios_mock_runner.py", add_help=True)
    ap.add_argument("--state", default="")
    ap.add_argument("--control", default="auto")
    ap.add_argument("--control-bind", default="127.0.0.1")
    ap.add_argument("--control-token-file", default="")
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--window", default="")
    ap.add_argument("--fresh", action="store_true")
    ap.add_argument("--data-slots", default="")
    ap.add_argument("--device", default="")
    ap.add_argument("--appearance", default="")
    ap.add_argument("--locale", default="")
    ap.add_argument("--timezone", default="")
    ap.add_argument("--clock", default="")
    ap.add_argument("--location", default="")
    ap.add_argument("--audio", choices=("on", "mute", "off"), default="off")
    ap.add_argument("--max-fps", type=int, default=60)
    ap.add_argument("--permissions", default="")
    ap.add_argument("--biometrics", default="")
    ap.add_argument("--no-network", action="store_true")
    ap.add_argument("--timeout", type=float, default=0.0)
    ap.add_argument("--shot", default="")
    ap.add_argument("--exit-after-first-frame", action="store_true")
    ap.add_argument("--ios-backend", default="auto", choices=["auto", "coresim", "uikitmac"])
    ap.add_argument("--ios-profile", default="diet", choices=["diet", "full"])
    ap.add_argument("--ios-keep", default="")
    ap.add_argument("--ios-device", default="")
    ap.add_argument("--ios-net-proxy", default="")
    ap.add_argument("--ios-ca-cert", default="")
    return ap


def main(argv=None):
    ap = build_parser()
    args, rest = ap.parse_known_args(argv)
    # Extract the target bundle path (prefer .ipa/.app/.app.zip, else last non-option arg).
    targets = [a for a in rest if not a.startswith("-")]
    ios_targets = [a for a in targets if a.rstrip("/").lower().endswith((".ipa", ".app", ".app.zip"))]
    if not targets:
        print("ios_mock_runner: missing .ipa / .app / .app.zip target", file=sys.stderr)
        return 2
    target = ios_targets[-1] if ios_targets else targets[-1]
    if not os.path.exists(target):
        print(f"ios_mock_runner: target not found: {target}", file=sys.stderr)
        return 2

    meta = inspect_target(target)
    runner = MockIosRunner(target, args, meta)

    def _stop(_sig, _frame):
        runner.exit_reason = "signal"
        runner.running = False

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)
    return runner.run()


if __name__ == "__main__":
    sys.exit(main())
