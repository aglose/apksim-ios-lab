#!/usr/bin/env python3
"""Real headless-browser end-to-end UI check for apksim iOS support (`serve.html` and `compare.html`).

Boots live `apksim serve` instances on loopback ports and drives Google Chrome / Chromium
via Playwright (zero console errors, zero uncaught page errors) across 4 suites:
  1. iOS live session in `serve.html` (`APKSIM_IOS_RUNNER=scripts/ios_mock_runner.py`,
     `--allow-share`, default shell enabled):
       - Catalog lists iOS `.app.zip` / `.ipa` entries alongside Android `.apk`
       - WebSocket `i` announces `platform: "ios"` and `<canvas id="screen">` paints
         real non-blank pixels from decoded frames
       - iOS controls (`#iosControls`, Lock, Face ID Match/No Match, Location, Network)
         are visible with non-zero bounding boxes; Android-only controls (Back, Text size,
         `adb shell` card) are hidden
       - Interactive controls (Face ID Match/No Match, Location, Network, Dark/Light,
         Rotate left/right, Lock, and clicking the Increment button on `<canvas>`) update
         rendered pixels / canvas dimensions cleanly with zero JS or command errors
       - View-only Share (`--allow-share` -> `/?join=ID&key=KEY` in a second isolated
         browser context) receives live frames and reflects host updates
  2. Linux `serve --allow-beam` WITHOUT `APKSIM_IOS_RUNNER` -> Beam UX:
       - Selecting and starting an iOS app renders `#iosBeamCard` + Beam overlay visibly
         with actionable macOS `apksim beam` guidance and zero console/page errors
       - Clicking "Run on this Mac" (`#iosBeamGo`) on Linux shows guidance cleanly without
         triggering console/HTTP errors
       - Selecting a FairPlay-encrypted `.ipa` shows the encrypted-IPA explanation card
  3. Android regression check in `serve.html`:
       - Pre-selection default state and switching iOS -> Android keep `#iosControls`,
         `#lockBtn`, and `#iosBeamCard` hidden (`display: none`) while `#back` and
         `#fontscale` remain visible
  4. Side-by-side `compare.html` (`/?compare=A,B` with two iOS builds):
       - Both `#cvA` and `#cvB` paint non-blank frames with zero JS errors
       - Android-only `#back` and `#fontscale` are hidden
       - Driving side A only (`Increment` tap on `#cvA`) updates `#cvA` pixels and
         triggers a non-zero pixel diff in `#cvD` / `#sum`
"""
import json
import os
import plistlib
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

from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
LAUNCHER = os.path.join(ROOT, "apksim")
MOCK_RUNNER = os.path.join(ROOT, "scripts", "ios_mock_runner.py")
ANDROID_FIXTURE_APK = os.path.join(ROOT, "testapks", "gaps-fixture", "gaps-fixture.apk")

FAILS = []


def check(cond, msg):
    print(("ok   " if cond else "FAIL ") + msg, flush=True)
    if not cond:
        FAILS.append(msg)
    return bool(cond)


def find_chrome():
    for env_key in ("APKSIM_CHROME", "CHROME"):
        p = os.environ.get(env_key)
        if p and os.path.isfile(p):
            return p
    for p in (
        "/usr/bin/google-chrome",
        "/usr/bin/chromium",
        "/usr/bin/chromium-browser",
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    ):
        if os.path.isfile(p):
            return p
    return None


def find_free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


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
        "CFBundleShortVersionString": "1.2.3",
        "CFBundleVersion": "42",
        "MinimumOSVersion": "16.0",
        "DTPlatformName": dt_platform,
        "UIDeviceFamily": [1, 2],
    }
    return plistlib.dumps(obj, fmt=plistlib.FMT_BINARY if binary else plistlib.FMT_XML)


def create_apps_dir(tmp):
    apps_dir = os.path.join(tmp, "apps")
    os.makedirs(apps_dir, exist_ok=True)

    sim_zip = os.path.join(apps_dir, "SimDemo.app.zip")
    with zipfile.ZipFile(sim_zip, "w") as zf:
        zf.writestr("SimDemo.app/Info.plist", make_info_plist("com.example.simdemo", "Sim Demo", "SimDemo", "iphonesimulator", binary=False))
        zf.writestr("SimDemo.app/SimDemo", make_macho_64(platform=7, encrypted=False))

    dev_ipa = os.path.join(apps_dir, "DeviceDemo.ipa")
    with zipfile.ZipFile(dev_ipa, "w") as zf:
        zf.writestr("Payload/DeviceDemo.app/Info.plist", make_info_plist("com.example.devicedemo", "Device Demo", "DeviceDemo", "iphoneos", binary=True))
        zf.writestr("Payload/DeviceDemo.app/DeviceDemo", make_macho_64(platform=2, encrypted=False))

    enc_ipa = os.path.join(apps_dir, "EncryptedDemo.ipa")
    with zipfile.ZipFile(enc_ipa, "w") as zf:
        zf.writestr("Payload/EncryptedDemo.app/Info.plist", make_info_plist("com.example.encrypted", "Encrypted Demo", "EncryptedDemo", "iphoneos", binary=True))
        zf.writestr("Payload/EncryptedDemo.app/EncryptedDemo", make_macho_64(platform=2, encrypted=True))

    if os.path.isfile(ANDROID_FIXTURE_APK):
        shutil.copy2(ANDROID_FIXTURE_APK, os.path.join(apps_dir, "AndroidDemo.apk"))
    else:
        # Minimal valid APK zip fallback if fixture APK is absent
        with zipfile.ZipFile(os.path.join(apps_dir, "AndroidDemo.apk"), "w") as zf:
            zf.writestr("AndroidManifest.xml", b"\x03\x00\x08\x00" + b"\x00" * 32)
            zf.writestr("classes.dex", b"dex\n035\x00" + b"\x00" * 104)

    return apps_dir


class ServeProcess:
    def __init__(self, apps_dir, state_dir, with_runner=True, extra_args=None):
        self.port = find_free_port()
        self.url = f"http://127.0.0.1:{self.port}"
        self.stderr_lines = []
        env = dict(os.environ, APKSIM_HOME=state_dir, APKSIM_STANDBY="0")
        if with_runner:
            env["APKSIM_IOS_RUNNER"] = MOCK_RUNNER
        else:
            env.pop("APKSIM_IOS_RUNNER", None)
        jdk25_java = "/usr/lib/jvm/java-25-openjdk-amd64/bin/java"
        if not env.get("APKSIM_JAVA") and os.path.isfile(jdk25_java):
            env["APKSIM_JAVA"] = jdk25_java
            env["JAVA_HOME"] = "/usr/lib/jvm/java-25-openjdk-amd64"
        cmd = [LAUNCHER, "serve", "--port", str(self.port), "--apps", apps_dir, "--warm-standby", "0"]
        if extra_args:
            cmd.extend(extra_args)
        self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, env=env)
        self._drainer = threading.Thread(target=self._drain, daemon=True)
        self._drainer.start()

    def _drain(self):
        for ln in self.proc.stderr:
            self.stderr_lines.append(ln.rstrip("\n"))

    def wait_ready(self, timeout=20.0):
        deadline = time.time() + timeout
        while time.time() < deadline and self.proc.poll() is None:
            try:
                with urllib.request.urlopen(self.url + "/api/apps", timeout=2) as r:
                    return json.loads(r.read().decode("utf-8"))
            except Exception:
                time.sleep(0.2)
        raise RuntimeError(f"serve did not become ready (rc={self.proc.poll()}, err={self.stderr_lines[-8:]})")

    def stop(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=8)
            except subprocess.TimeoutExpired:
                self.proc.kill()


def until(pred, timeout=15.0, interval=0.15, page=None):
    end = time.time() + timeout
    last = None
    while time.time() < end:
        try:
            last = pred()
            if last:
                return last
        except Exception:
            pass
        if page is not None:
            page.wait_for_timeout(int(interval * 1000))
        else:
            time.sleep(interval)
    return last


def attach_error_listeners(page, label):
    errors = []

    def on_console(msg):
        if msg.type == "error":
            errors.append(f"[{label} console.error] {msg.text}")

    def on_pageerror(exc):
        errors.append(f"[{label} pageerror] {exc}")

    page.on("console", on_console)
    page.on("pageerror", on_pageerror)
    return errors


def sample_canvas_rgb(page, canvas_id="screen"):
    """Returns dict with width, height, center RGB [r, g, b, a], and non_blank flag."""
    return page.evaluate(
        """(cid) => {
            const c = document.getElementById(cid);
            if (!c || !c.width || !c.height) return { width: 0, height: 0, rgb: [0,0,0,0], nonBlank: false };
            const ctx = c.getContext('2d');
            const w = c.width, h = c.height;
            const d = ctx.getImageData(0, 0, w, h).data;
            let nonZeroRgb = 0;
            const step = Math.max(4, Math.floor(d.length / 4000) * 4);
            for (let i = 0; i < d.length; i += step) {
                if (d[i] > 0 || d[i+1] > 0 || d[i+2] > 0) nonZeroRgb++;
            }
            const mid = (Math.floor(h / 2) * w + Math.floor(w / 2)) * 4;
            return {
                width: w,
                height: h,
                rgb: [d[mid], d[mid + 1], d[mid + 2], d[mid + 3]],
                nonBlank: nonZeroRgb > 0 && d[mid + 3] === 255
            };
        }""",
        canvas_id,
    )


def elem_box_and_display(page, selector):
    return page.evaluate(
        """(sel) => {
            const el = document.querySelector(sel);
            if (!el) return { exists: false };
            const cs = getComputedStyle(el);
            const r = el.getBoundingClientRect();
            return {
                exists: true,
                hiddenAttr: el.hidden,
                display: cs.display,
                width: r.width,
                height: r.height,
                visible: cs.display !== 'none' && r.width > 0 && r.height > 0
            };
        }""",
        selector,
    )


# ------------------------------------------------------------------ Suite 1 + 3 + 4 (with runner)

def run_with_runner_suites(browser, apps_dir, tmp):
    print("\n=== Suite 1, 3, 4: Live iOS session + Share + Android regression + Compare ===", flush=True)
    state_dir = os.path.join(tmp, "state-runner")
    os.makedirs(state_dir, exist_ok=True)
    srv = ServeProcess(
        apps_dir,
        state_dir,
        with_runner=True,
        extra_args=["--allow-share", "--max", "4"],
    )
    try:
        apps = srv.wait_ready()
        sim_app = next((a for a in apps if a.get("bundleId") == "com.example.simdemo"), None)
        dev_app = next((a for a in apps if a.get("bundleId") == "com.example.devicedemo"), None)
        and_app = next((a for a in apps if a.get("platform") == "android"), None)
        check(sim_app is not None and dev_app is not None and and_app is not None,
              f"catalog returned SimDemo, DeviceDemo, and AndroidDemo ({[a['name'] for a in apps]})")
        if not (sim_app and dev_app and and_app):
            return

        # -------- Suite 1 & 3: serve.html --------
        ctx = browser.new_context(viewport={"width": 1280, "height": 960})
        ctx.grant_permissions(["clipboard-read", "clipboard-write"], origin=srv.url)
        page = ctx.new_page()
        errors = attach_error_listeners(page, "serve-ios")

        ws_info_msgs = []

        def on_ws(ws):
            def on_frame(payload):
                if isinstance(payload, str) and payload.startswith("i "):
                    try:
                        ws_info_msgs.append(json.loads(payload[2:]))
                    except Exception:
                        pass
            ws.on("framereceived", on_frame)

        page.on("websocket", on_ws)
        page.goto(srv.url + "/", wait_until="networkidle")

        # Wait for catalog options to load
        until(lambda: page.locator("#app option").count() >= 4, 10)
        opt_texts = page.locator("#app option").all_text_contents()
        check(any("SimDemo.app.zip (iOS)" in t for t in opt_texts) and any("DeviceDemo.ipa (iOS)" in t for t in opt_texts),
              f"serve.html catalog shows iOS .app.zip and .ipa entries ({opt_texts})")

        # Suite 3a: Default pre-iOS state
        ios_ctl_init = elem_box_and_display(page, "#iosControls")
        back_init = elem_box_and_display(page, "#back")
        font_init = elem_box_and_display(page, "#fontscale")
        lock_init = elem_box_and_display(page, "#lockBtn")
        beam_init = elem_box_and_display(page, "#iosBeamCard")
        check(ios_ctl_init["display"] == "none" and not ios_ctl_init["visible"],
              f"default state: #iosControls is display:none ({ios_ctl_init})")
        check(not lock_init["visible"] and not beam_init["visible"],
              "default state: #lockBtn and #iosBeamCard are hidden")
        check(back_init["visible"] and font_init["visible"],
              "default state: Android #back and #fontscale are visible")

        # Suite 3b: Select iOS app, then switch back to Android app -> verify Android UI restores cleanly
        page.select_option("#app", sim_app["id"])
        until(lambda: elem_box_and_display(page, "#iosControls")["visible"], 5)
        check(elem_box_and_display(page, "#iosControls")["visible"],
              "selecting iOS app in catalog shows #iosControls")
        page.select_option("#app", and_app["id"])
        until(lambda: not elem_box_and_display(page, "#iosControls")["visible"], 5)
        ios_ctl_and = elem_box_and_display(page, "#iosControls")
        back_and = elem_box_and_display(page, "#back")
        font_and = elem_box_and_display(page, "#fontscale")
        lock_and = elem_box_and_display(page, "#lockBtn")
        beam_and = elem_box_and_display(page, "#iosBeamCard")
        title_and = page.locator("#deviceCardTitle").text_content()
        check(ios_ctl_and["display"] == "none" and not ios_ctl_and["visible"] and not lock_and["visible"] and not beam_and["visible"],
              f"Android selection: #iosControls/#lockBtn/#iosBeamCard stay display:none ({ios_ctl_and})")
        check(back_and["visible"] and font_and["visible"] and title_and == "Device",
              f"Android selection: #back/#fontscale visible and card title='Device' (got {title_and!r})")

        # Suite 1: Select SimDemo.app.zip and Start live iOS session
        page.select_option("#app", sim_app["id"])
        until(lambda: not page.locator("#start").is_disabled(), 5)
        page.click("#start")

        # Wait for WS `i` message with platform=ios AND decoded canvas frames
        got_ios_info = until(lambda: any(m.get("platform") == "ios" for m in ws_info_msgs), 15, page=page)
        check(got_ios_info, f"WebSocket 'i' received with platform='ios' ({ws_info_msgs[:1]})")

        got_frames = until(lambda: (page.evaluate("window.apksimStats().frames") or 0) > 0, 15, page=page)
        check(got_frames, f"serve.html received and painted live iOS frames (stats={page.evaluate('window.apksimStats()')})")

        px0 = sample_canvas_rgb(page, "screen")
        check(px0["nonBlank"] and px0["rgb"][0] > 200 and px0["rgb"][1] > 200 and px0["rgb"][2] > 200,
              f"<canvas id='screen'> painted non-blank light-theme pixels ({px0})")

        # Verify iOS controls visible with non-zero bounding boxes, Android controls hidden
        for sel, label in (
            ("#iosControls", "#iosControls container"),
            ("#lockBtn", "Lock button"),
            ("#bioMatch", "Face ID Match button"),
            ("#bioNomatch", "Face ID No Match button"),
            ("#locInput", "Location input"),
            ("#locSet", "Location Set button"),
            ("#netCond", "Network conditions select"),
        ):
            info = elem_box_and_display(page, sel)
            check(info["visible"], f"iOS session: {label} visible with non-zero bbox ({info['width']:.0f}x{info['height']:.0f})")

        check(page.locator("#deviceCardTitle").text_content() == "iOS Device",
              "iOS session: device card title is 'iOS Device'")

        for sel, label in (
            ("#back", "Android Back button"),
            ("#fontscale", "Android Text size select"),
            ("#shellCard", "Android adb shell card (shell enabled by default on server)"),
        ):
            info = elem_box_and_display(page, sel)
            check(info["display"] == "none" and not info["visible"],
                  f"iOS session: {label} is hidden ({info})")

        # Click Face ID Match & No Match
        f_before = page.evaluate("window.apksimStats().frames")
        page.click("#bioMatch")
        check(until(lambda: page.evaluate("window.apksimStats().frames") > f_before, 5),
              "Face ID Match button sent command and updated frame")
        f_before = page.evaluate("window.apksimStats().frames")
        page.click("#bioNomatch")
        check(until(lambda: page.evaluate("window.apksimStats().frames") > f_before, 5),
              "Face ID No Match button sent command and updated frame")

        # Location & Network conditions
        page.fill("#locInput", "37.7749 -122.4194")
        page.click("#locSet")
        page.select_option("#netCond", "3g")
        page.select_option("#netCond", "online")
        time.sleep(0.3)

        # Toggle Dark -> verify canvas turns dark -> toggle Light -> verify light again
        page.check("#dark")
        px_dark = until(
            lambda: (lambda p: p if p["nonBlank"] and p["rgb"][0] < 60 and p["rgb"][1] < 60 and p["rgb"][2] < 60 else None)(
                sample_canvas_rgb(page, "screen")
            ),
            8,
        )
        check(px_dark is not None, f"Dark mode toggle painted dark pixels on canvas ({sample_canvas_rgb(page, 'screen')})")

        page.uncheck("#dark")
        px_light = until(
            lambda: (lambda p: p if p["nonBlank"] and p["rgb"][0] > 200 and p["rgb"][1] > 200 and p["rgb"][2] > 200 else None)(
                sample_canvas_rgb(page, "screen")
            ),
            8,
        )
        check(px_light is not None, f"Light mode toggle painted light pixels again ({sample_canvas_rgb(page, 'screen')})")

        # Rotate left -> landscape, rotate right -> portrait
        w0, h0 = px_light["width"], px_light["height"]
        check(w0 < h0, f"initial iOS orientation is portrait ({w0}x{h0})")
        page.click("#rotl")
        rot_land = until(
            lambda: (lambda st: st if st["width"] > st["height"] else None)(page.evaluate("window.apksimStats()")),
            8,
        )
        check(rot_land is not None, f"Rotate left switched canvas to landscape ({rot_land and (rot_land['width'], rot_land['height'])})")

        page.click("#rotr")
        rot_port = until(
            lambda: (lambda st: st if st["width"] < st["height"] else None)(page.evaluate("window.apksimStats()")),
            8,
        )
        check(rot_port is not None, f"Rotate right switched canvas back to portrait ({rot_port and (rot_port['width'], rot_port['height'])})")

        # Click Lock
        f_before = page.evaluate("window.apksimStats().frames")
        page.click("#lockBtn")
        check(until(lambda: page.evaluate("window.apksimStats().frames") > f_before, 5),
              "Lock button sent command and updated frame")

        # Click Increment button on the <canvas> (bounds y=360..480 of h=2556 -> center y=420)
        cbox = page.locator("#screen").bounding_box()
        tap_x = cbox["x"] + cbox["width"] * 0.5
        tap_y = cbox["y"] + cbox["height"] * (420.0 / 2556.0)
        page.mouse.click(tap_x, tap_y)
        px_accent = until(
            lambda: (lambda p: p if p["nonBlank"] and p["rgb"][2] > p["rgb"][0] + 100 else None)(
                sample_canvas_rgb(page, "screen")
            ),
            8,
        )
        check(px_accent is not None,
              f"clicking canvas Increment coordinates mutated app state and painted blue accent frame ({sample_canvas_rgb(page, 'screen')})")

        # Keyboard typing + Escape on focused iOS canvas
        f_before = page.evaluate("window.apksimStats().frames")
        page.keyboard.type("ios")
        page.keyboard.press("Escape")
        check(until(lambda: page.evaluate("window.apksimStats().frames") > f_before, 5, page=page),
              "keyboard input + Escape on iOS canvas updated frames cleanly")

        # Verify session log has no errors
        log_text = page.locator("#log").text_content() or ""
        log_lower = log_text.lower()
        check("error" not in log_lower and "unknown command" not in log_lower and "refused" not in log_lower,
              f"session log contains no command errors (log tail={log_text[-200:]!r})")

        # -------- View-only Share (--allow-share) --------
        check(elem_box_and_display(page, "#shareRow")["visible"],
              "View-only Share row (#shareRow) is visible with --allow-share")
        page.click("#share")
        page.wait_for_timeout(300)
        share_url = page.evaluate("navigator.clipboard.readText()")
        if not share_url or "join=" not in share_url:
            share_url = page.locator("#link").input_value()
        check("join=" in share_url and "key=" in share_url, f"copied view-only share URL ({share_url})")

        viewer_ctx = browser.new_context(viewport={"width": 1000, "height": 900})
        viewer_page = viewer_ctx.new_page()
        viewer_errors = attach_error_listeners(viewer_page, "serve-viewer")
        try:
            viewer_page.goto(share_url, wait_until="networkidle")
            v_frames = until(lambda: (viewer_page.evaluate("window.apksimStats().frames") or 0) > 0, 15, page=viewer_page)
            check(v_frames, f"view-only share tab received live frames (stats={viewer_page.evaluate('window.apksimStats()')})")
            v_px = sample_canvas_rgb(viewer_page, "screen")
            check(v_px["nonBlank"] and v_px["rgb"][2] > v_px["rgb"][0] + 100,
                  f"view-only share tab painted live non-blank accent pixels ({v_px})")
            watching_txt = viewer_page.locator("#watching").text_content() or ""
            check("Watching" in watching_txt and "view only" in watching_txt,
                  f"view-only banner shown ({watching_txt!r})")
            host_viewers = until(lambda: (page.locator("#viewers").text_content() or "").strip() == "1 watching", 8, page=page)
            check(host_viewers, f"host page shows '1 watching' (got {page.locator('#viewers').text_content()!r})")

            # Host clicks Increment again (counter 1 -> 2, returns to light bg) -> viewer updates too
            v_f0 = viewer_page.evaluate("window.apksimStats().frames")
            page.mouse.click(tap_x, tap_y)
            v_updated = until(
                lambda: (lambda p: p if p["nonBlank"] and p["rgb"][0] > 200 and p["rgb"][1] > 200 else None)(
                    sample_canvas_rgb(viewer_page, "screen")
                ),
                8,
                page=viewer_page,
            )
            check(v_updated is not None and viewer_page.evaluate("window.apksimStats().frames") > v_f0,
                  f"view-only share tab received live frame update after host interaction ({sample_canvas_rgb(viewer_page, 'screen')})")
            check(len(viewer_errors) == 0, f"view-only share tab had ZERO console/page errors ({viewer_errors})")
        finally:
            viewer_ctx.close()

        # Stop host session cleanly, then test uploading a fresh iOS .app.zip via browser UI
        page.select_option("#netCond", "3g")
        page.click("#stop")
        page.wait_for_timeout(400)
        upload_zip = os.path.join(tmp, "UploadedDemo.app.zip")
        with zipfile.ZipFile(upload_zip, "w") as zf:
            zf.writestr("UploadedDemo.app/Info.plist", make_info_plist("com.example.uploaded", "Uploaded Demo", "UploadedDemo", "iphonesimulator", binary=False))
            zf.writestr("UploadedDemo.app/UploadedDemo", make_macho_64(platform=7, encrypted=False))
        page.set_input_files("#file", upload_zip)
        uploaded_opt = until(
            lambda: any("UploadedDemo.app.zip" in t and "(iOS)" in t for t in page.locator("#app option").all_text_contents()),
            10,
            page=page,
        )
        check(uploaded_opt, f"browser upload of .app.zip added iOS entry to catalog ({page.locator('#app option').all_text_contents()})")
        check(elem_box_and_display(page, "#iosControls")["visible"],
              "uploaded iOS .app.zip auto-selected and kept #iosControls visible")

        # A new session's network is online, whatever the last one's was.
        n_infos = len(ws_info_msgs)
        until(lambda: not page.locator("#start").is_disabled(), 5, page=page)
        page.click("#start")
        restarted = until(lambda: len(ws_info_msgs) > n_infos and (page.evaluate("window.apksimStats().frames") or 0) > 0, 15, page=page)
        check(restarted and page.locator("#netCond").input_value() == "online",
              f"a new session shows its own network condition ({page.locator('#netCond').input_value()!r})")

        # A build known as iOS's only once the server has downloaded it: `i` still says android, then `d` says ios.
        page.evaluate("""onText('i {"id":"late","app":"Nightly","platform":"android","device":"phone"}')""")
        page.evaluate("""onText('d {"skin":null,"device":"phone","platform":"ios"}')""")
        check(elem_box_and_display(page, "#iosControls")["visible"] and not elem_box_and_display(page, "#back")["visible"],
              "a build that turns out to be iOS's gets the iOS controls")
        page.click("#stop")

        check(len(errors) == 0, f"serve.html iOS live session had ZERO console/page errors ({errors})")
        ctx.close()

        # -------- Suite 4: Side-by-side compare.html --------
        print("\n=== Suite 4: Side-by-side compare.html (two iOS builds) ===", flush=True)
        cmp_ctx = browser.new_context(viewport={"width": 1440, "height": 900})
        cmp_page = cmp_ctx.new_page()
        cmp_errors = attach_error_listeners(cmp_page, "compare-ios")
        try:
            cmp_url = f"{srv.url}/?compare={sim_app['id']},{dev_app['id']}"
            cmp_page.goto(cmp_url, wait_until="networkidle")

            both_ready = until(
                lambda: (lambda st: st if st["a"]["frames"] > 0 and st["b"]["frames"] > 0 and st["diff"]["computed"] else None)(
                    cmp_page.evaluate("window.apksimCompare()")
                ),
                20,
            )
            check(both_ready is not None, f"compare.html streamed both iOS sessions and computed diff ({both_ready})")

            px_a = sample_canvas_rgb(cmp_page, "cvA")
            px_b = sample_canvas_rgb(cmp_page, "cvB")
            px_d = sample_canvas_rgb(cmp_page, "cvD")
            check(px_a["nonBlank"] and px_b["nonBlank"],
                  f"compare.html painted non-blank pixels on both #cvA ({px_a['rgb']}) and #cvB ({px_b['rgb']})")
            check(px_d["width"] > 0 and px_d["height"] > 0,
                  f"compare.html diff canvas #cvD sized ({px_d['width']}x{px_d['height']})")

            name_a = cmp_page.locator("#nameA").text_content() or ""
            name_b = cmp_page.locator("#nameB").text_content() or ""
            check("(iOS)" in name_a and "(iOS)" in name_b,
                  f"compare.html labels both panes as (iOS) (A={name_a!r}, B={name_b!r})")
            check(not elem_box_and_display(cmp_page, "#back")["visible"]
                  and not elem_box_and_display(cmp_page, "#fontscale")["visible"],
                  "compare.html hides Android-only #back and #fontscale when comparing iOS builds")

            # Drive side A only and click Increment on #cvA -> A turns blue, diff > 0
            cmp_page.select_option("#drive", "a")
            box_a = cmp_page.locator("#cvA").bounding_box()
            cmp_page.mouse.click(box_a["x"] + box_a["width"] * 0.5, box_a["y"] + box_a["height"] * (420.0 / 2556.0))
            diverged = until(
                lambda: (lambda st: st if st["diff"]["computed"] and st["diff"]["count"] > 0 else None)(
                    cmp_page.evaluate("window.apksimCompare(true)")
                ),
                10,
            )
            check(diverged is not None,
                  f"compare.html detected live pixel divergence after driving side A ({diverged and diverged['diff']})")
            sum_txt = cmp_page.locator("#sum").text_content() or ""
            check("pixels differ" in sum_txt, f"compare.html summary updated ({sum_txt!r})")

            cmp_page.click("#stop")
            time.sleep(0.3)
            check(len(cmp_errors) == 0, f"compare.html had ZERO console/page errors ({cmp_errors})")
        finally:
            cmp_ctx.close()
    finally:
        srv.stop()


# ------------------------------------------------------------------ Suite 2: Linux serve without iOS runner -> Beam UX

def run_linux_beam_ux_suite(browser, apps_dir, tmp):
    print("\n=== Suite 2: Linux serve --allow-beam WITHOUT APKSIM_IOS_RUNNER -> Beam UX ===", flush=True)
    state_dir = os.path.join(tmp, "state-beam-ux")
    os.makedirs(state_dir, exist_ok=True)
    srv = ServeProcess(
        apps_dir,
        state_dir,
        with_runner=False,
        extra_args=["--allow-beam"],
    )
    try:
        apps = srv.wait_ready()
        sim_app = next((a for a in apps if a.get("bundleId") == "com.example.simdemo"), None)
        enc_app = next((a for a in apps if a.get("bundleId") == "com.example.encrypted"), None)
        and_app = next((a for a in apps if a.get("platform") == "android"), None)
        check(sim_app is not None and sim_app.get("serverSupported") is False and sim_app.get("beamSupported") is True,
              f"Linux serve without runner reports serverSupported=false, beamSupported=true ({sim_app})")
        check(enc_app is not None and enc_app.get("encrypted") is True,
              f"Linux serve reports encrypted=true for FairPlay IPA ({enc_app})")
        if not (sim_app and enc_app):
            return

        ctx = browser.new_context(viewport={"width": 1280, "height": 960})
        page = ctx.new_page()
        errors = attach_error_listeners(page, "serve-linux-beam")
        ws_d_msgs = []

        def on_ws(ws):
            def on_frame(payload):
                if isinstance(payload, str) and payload.startswith("d "):
                    try:
                        ws_d_msgs.append(json.loads(payload[2:]))
                    except Exception:
                        pass
            ws.on("framereceived", on_frame)

        page.on("websocket", on_ws)
        page.goto(srv.url + "/", wait_until="networkidle")
        until(lambda: page.locator("#app option").count() >= 4, 10)

        # Select SimDemo.app.zip -> #iosBeamCard becomes visible with actionable guidance
        page.select_option("#app", sim_app["id"])
        until(lambda: elem_box_and_display(page, "#iosBeamCard")["visible"], 5)
        card = elem_box_and_display(page, "#iosBeamCard")
        title = page.locator("#iosBeamTitle").text_content() or ""
        body = page.locator("#iosBeamBody").text_content() or ""
        cmd_txt = page.locator("#iosBeamCmd").text_content() or ""
        check(card["visible"], f"#iosBeamCard rendered visibly ({card['width']:.0f}x{card['height']:.0f})")
        check("Beam" in title and "Linux" in body and "apksim beam" in cmd_txt,
              f"#iosBeamCard contains actionable Beam guidance (title={title!r}, cmd={cmd_txt!r})")
        check(elem_box_and_display(page, "#iosBeamCopy")["visible"] and elem_box_and_display(page, "#iosBeamGo")["visible"],
              "#iosBeamCopy and #iosBeamGo buttons are visible")

        # Click Start -> server sends beamRequired=true, overlay shows Beam prompt
        page.click("#start")
        got_beam_req = until(lambda: any(m.get("beamRequired") is True for m in ws_d_msgs), 10, page=page)
        check(got_beam_req, f"WebSocket received d beamRequired=true ({ws_d_msgs})")

        ov_visible = until(lambda: elem_box_and_display(page, "#overlay")["visible"], 5, page=page)
        ov_text = page.locator("#overlayText").text_content() or ""
        ov_btn = page.locator("#overlayBtn").text_content() or ""
        check(ov_visible and "beam" in ov_text.lower() and "Mac" in ov_btn,
              f"overlay shows actionable Beam prompt (text={ov_text!r}, btn={ov_btn!r})")
        check(elem_box_and_display(page, "#iosBeamCard")["visible"],
              "#iosBeamCard remains visible after Start")

        # Click "Run on this Mac" (#iosBeamGo) -> must NOT cause a 404 console error on Linux!
        page.click("#iosBeamGo")
        state_msg = until(
            lambda: (lambda s: s if s and "Connecting" not in s else None)(
                (page.locator("#iosBeamState").text_content() or "").strip()
            ),
            8,
            page=page,
        ) or (page.locator("#iosBeamState").text_content() or "").strip()
        check(bool(state_msg) and "Connecting" not in state_msg,
              f"clicking #iosBeamGo on Linux settles on clear guidance ({state_msg!r})")

        # Select EncryptedDemo.ipa -> #iosBeamCard switches to encrypted IPA explanation
        page.select_option("#app", enc_app["id"])
        enc_title = until(
            lambda: (lambda t: t if "Encrypted" in t else None)(page.locator("#iosBeamTitle").text_content() or ""),
            5,
        )
        check(enc_title is not None and elem_box_and_display(page, "#iosBeamCard")["visible"]
              and not elem_box_and_display(page, "#iosBeamGo")["visible"],
              f"Encrypted .ipa shows encrypted-binary explanation and hides Run button (title={enc_title!r})")

        # Switch to Android app -> #iosBeamCard and #iosControls hide cleanly
        if and_app:
            page.select_option("#app", and_app["id"])
            until(lambda: not elem_box_and_display(page, "#iosBeamCard")["visible"], 5)
            check(not elem_box_and_display(page, "#iosBeamCard")["visible"]
                  and not elem_box_and_display(page, "#iosControls")["visible"],
                  "switching from iOS to Android hides both #iosBeamCard and #iosControls")

        check(len(errors) == 0, f"Linux Beam UX suite had ZERO console/page errors ({errors})")
        ctx.close()
    finally:
        srv.stop()


def main():
    jar = os.path.join(ROOT, "work", "apksim.jar")
    if not os.path.isfile(jar):
        print("FAIL work/apksim.jar not found — run scripts/build.sh first", file=sys.stderr)
        return 1

    chrome_path = find_chrome()
    tmp = tempfile.mkdtemp(prefix="apksim-ios-browser-e2e-")
    try:
        apps_dir = create_apps_dir(tmp)
        with sync_playwright() as p:
            launch_kwargs = {"headless": True, "args": ["--no-sandbox", "--disable-dev-shm-usage"]}
            if chrome_path:
                launch_kwargs["executable_path"] = chrome_path
            browser = p.chromium.launch(**launch_kwargs)
            try:
                run_with_runner_suites(browser, apps_dir, tmp)
                run_linux_beam_ux_suite(browser, apps_dir, tmp)
            finally:
                browser.close()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    if FAILS:
        print(f"\nios-browser-e2e-check: {len(FAILS)} failure(s):", file=sys.stderr)
        for f in FAILS:
            print("  - " + f, file=sys.stderr)
        return 1
    print("\nios-browser-e2e-check: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
