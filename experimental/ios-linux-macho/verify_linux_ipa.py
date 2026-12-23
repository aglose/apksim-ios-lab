#!/usr/bin/env python3
"""End-to-end verification of real Xcode arm64 iphoneos .ipa binaries running inside Linux."""
import os
import platform
import socket
import subprocess
import sys
import tempfile
import time


def send_cmd(port: int, cmd: str) -> str:
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.sendall((cmd + "\n").encode())
    data = b""
    while not data.endswith(b"\n"):
        chunk = s.recv(4096)
        if not chunk:
            break
        data += chunk
    s.close()
    return data.decode(errors="replace").rstrip("\r\n")


def wait_ready(port: int, proc: subprocess.Popen) -> float:
    t0 = time.monotonic()
    for _ in range(100):
        if proc.poll() is not None:
            raise RuntimeError(f"runner exited early rc={proc.returncode}")
        try:
            if send_cmd(port, "ping") == "pong":
                return (time.monotonic() - t0) * 1000.0
        except OSError:
            time.sleep(0.02)
    raise RuntimeError("timed out waiting for control port")


def verify_demo_app(bin_path: str, ipa_path: str, out_dir: str) -> None:
    port = 17701
    proc = subprocess.Popen([bin_path, "--control", str(port), ipa_path])
    try:
        ms = wait_ready(port, proc)
        stats = send_cmd(port, "stats")
        assert "backend=linux-macho" in stats and "dev.apksim.DemoApp" in stats, stats
        assert send_cmd(port, "display") == "786x1704 @2x"
        nodes0 = send_cmd(port, "nodes")
        assert 'text="Count: 0"' in nodes0, nodes0
        for _ in range(3):
            assert send_cmd(port, "tap-text Increment").startswith("tapped ")
        nodes3 = send_cmd(port, "nodes")
        assert 'text="Count: 3"' in nodes3 and 'text="Status: Tapped 3x in Linux"' in nodes3, nodes3
        assert send_cmd(port, "tap-text Toggle Theme").startswith("tapped ")
        assert 'text="Theme: Light"' in send_cmd(port, "nodes")
        assert send_cmd(port, "tap-text Reset").startswith("tapped ")
        assert 'text="Count: 0"' in send_cmd(port, "nodes")
        shot = os.path.join(out_dir, "demo.png")
        assert send_cmd(port, f"shot {shot}") == "ok"
        assert os.path.getsize(shot) > 5000
        assert send_cmd(port, "quit") == "ok"
        proc.wait(timeout=5)
        assert proc.returncode == 0
        print(f"PASS DemoApp.ipa ({platform.system()} {platform.machine()}, ready in {ms:.0f} ms)")
    finally:
        if proc.poll() is None:
            proc.kill()


def verify_multiscreen_app(bin_path: str, ipa_path: str, out_dir: str) -> None:
    port = 17702
    data_dir = os.path.join(out_dir, "multi-data")
    os.makedirs(data_dir, exist_ok=True)
    proc = subprocess.Popen([bin_path, "--control", str(port), "--data", data_dir, ipa_path])
    try:
        ms = wait_ready(port, proc)
        stats = send_cmd(port, "stats")
        assert "dev.apksim.MultiScreenApp" in stats, stats
        nodes = send_cmd(port, "nodes")
        assert 'text="Tasks: 2"' in nodes and 'text="1. Load ARM64 Mach-O"' in nodes, nodes

        # Focus UITextField, type a new task, and tap Add
        assert send_cmd(port, "tap-text New task title").startswith("tapped ")
        assert send_cmd(port, "type Ship Linux IPA") == "ok"
        assert send_cmd(port, "tap-text Add").startswith("tapped ")
        nodes_added = send_cmd(port, "nodes")
        assert 'text="Tasks: 3"' in nodes_added and 'text="3. Ship Linux IPA"' in nodes_added, nodes_added
        shot_home = os.path.join(out_dir, "multi-home.png")
        assert send_cmd(port, f"shot {shot_home}") == "ok"

        # Navigate via UINavigationController to Settings, toggle UISwitch, verify NSUserDefaults
        assert send_cmd(port, "tap-text Open Settings").startswith("tapped ")
        nodes_set = send_cmd(port, "nodes")
        assert 'text="Settings"' in nodes_set and 'text="Persisted Total Added: 1"' in nodes_set, nodes_set
        assert 'text="Notifications: Disabled"' in nodes_set, nodes_set
        assert send_cmd(port, "tap-text OFF").startswith("tapped ")
        nodes_set2 = send_cmd(port, "nodes")
        assert 'text="Notifications: Enabled"' in nodes_set2 and 'text="ON"' in nodes_set2, nodes_set2
        shot_set = os.path.join(out_dir, "multi-settings.png")
        assert send_cmd(port, f"shot {shot_set}") == "ok"

        # Pop navigation stack via `back`
        assert send_cmd(port, "back") == "ok"
        assert 'text="Tasks: 3"' in send_cmd(port, "nodes")

        # Trigger UIAlertController and execute real compiled Objective-C capturing block!
        assert send_cmd(port, "tap-text Clear All").startswith("tapped ")
        nodes_alert = send_cmd(port, "nodes")
        assert 'text="Clear Tasks?"' in nodes_alert and 'text="Confirm Clear"' in nodes_alert, nodes_alert
        shot_alert = os.path.join(out_dir, "multi-alert.png")
        assert send_cmd(port, f"shot {shot_alert}") == "ok"
        assert send_cmd(port, "tap-text Confirm Clear").startswith("tapped ")
        nodes_cleared = send_cmd(port, "nodes")
        assert 'text="Tasks: 0"' in nodes_cleared, nodes_cleared

        assert send_cmd(port, "quit") == "ok"
        proc.wait(timeout=5)
        assert proc.returncode == 0
        # Verify NSUserDefaults actually persisted to disk
        defaults_txt = open(os.path.join(data_dir, "defaults.txt")).read()
        assert "total_added=1" in defaults_txt and "notif_enabled=1" in defaults_txt, defaults_txt
        print(f"PASS MultiScreenApp.ipa ({platform.system()} {platform.machine()}, ready in {ms:.0f} ms, defaults persisted)")
    finally:
        if proc.poll() is None:
            proc.kill()


def main() -> int:
    bin_path = sys.argv[1] if len(sys.argv) > 1 else "/usr/local/bin/apksim-ios-linux"
    app_dir = sys.argv[2] if len(sys.argv) > 2 else "/app"
    out_dir = sys.argv[3] if len(sys.argv) > 3 else tempfile.mkdtemp(prefix="apksim-ios-linux-verify-")
    os.makedirs(out_dir, exist_ok=True)
    verify_demo_app(bin_path, os.path.join(app_dir, "DemoApp.ipa"), out_dir)
    verify_multiscreen_app(bin_path, os.path.join(app_dir, "MultiScreenApp.ipa"), out_dir)
    print(f"ALL LINUX IPA CHECKS PASSED (screenshots in {out_dir})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
