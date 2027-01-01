#!/usr/bin/env python3
"""Self-contained check for scripts/ios_archive.py, scripts/compat.py (iOS), and apksim iOS routing.

Builds synthetic Mach-O (thin 32/64-bit, universal FAT & FAT64) + XML/binary Info.plist
fixtures (.ipa, .app.zip, .app) and verifies parsing, classification, zip-slip protection,
compat output (human + --json), and launcher routing (including APKSIM_IOS_RUNNER).
"""
import json
import os
from pathlib import Path
import plistlib
import stat
import struct
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import ios_archive  # noqa: E402

MH_MAGIC = 0xFEEDFACE
MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF

CPU_TYPE_X86_64 = 0x01000007
CPU_TYPE_ARM = 0x0000000C
CPU_TYPE_ARM64 = 0x0100000C

LC_VERSION_MIN_IPHONEOS = 0x25
LC_ENCRYPTION_INFO_64 = 0x2C
LC_BUILD_VERSION = 0x32


def pack_ver(major, minor=0, patch=0):
    return (major << 16) | (minor << 8) | patch


def build_macho_64(cpu_type, cpu_subtype=0, platform=None, minos=(16, 0, 0),
                   use_version_min=False, cryptid=0, include_enc=True):
    """Build a valid minimal 64-bit little-endian Mach-O header + load commands."""
    cmds = bytearray()
    ncmds = 0
    if platform is not None:
        cmds.extend(struct.pack("<IIIIII", LC_BUILD_VERSION, 24, platform,
                                pack_ver(*minos), pack_ver(18, 0, 0), 0))
        ncmds += 1
    if use_version_min:
        cmds.extend(struct.pack("<IIII", LC_VERSION_MIN_IPHONEOS, 16,
                                pack_ver(*minos), pack_ver(18, 0, 0)))
        ncmds += 1
    if include_enc:
        cmds.extend(struct.pack("<IIIIII", LC_ENCRYPTION_INFO_64, 24, 4096, 8192, cryptid, 0))
        ncmds += 1
    hdr = struct.pack("<IIIIIIII", MH_MAGIC_64, cpu_type, cpu_subtype, 2, ncmds, len(cmds), 0, 0)
    return bytes(hdr + cmds)


def build_macho_32(cpu_type, cpu_subtype=9, minos=(12, 0, 0)):
    """Build a valid minimal 32-bit little-endian Mach-O header + LC_VERSION_MIN_IPHONEOS."""
    cmds = struct.pack("<IIII", LC_VERSION_MIN_IPHONEOS, 16, pack_ver(*minos), pack_ver(12, 0, 0))
    hdr = struct.pack("<IIIIIII", MH_MAGIC, cpu_type, cpu_subtype, 2, 1, len(cmds), 0)
    return hdr + cmds


def build_fat(slices, fat64=False):
    """Wrap [(cpu_type, cpu_subtype, macho_bytes), ...] in a universal FAT or FAT64 binary."""
    magic = FAT_MAGIC_64 if fat64 else FAT_MAGIC
    entry_size = 32 if fat64 else 20
    offset = 8 + len(slices) * entry_size
    # Align slices to 16 bytes for realism.
    offset = (offset + 15) & ~15
    header = bytearray(struct.pack(">II", magic, len(slices)))
    body = bytearray()
    cur = offset
    for cpu_type, cpu_subtype, data in slices:
        if fat64:
            header.extend(struct.pack(">IIQQII", cpu_type, cpu_subtype, cur, len(data), 4, 0))
        else:
            header.extend(struct.pack(">IIIII", cpu_type, cpu_subtype, cur, len(data), 4))
        pad = cur - (offset + len(body))
        if pad > 0:
            body.extend(b"\x00" * pad)
        body.extend(data)
        cur = offset + len(body)
        cur = (cur + 15) & ~15
    pad0 = offset - len(header)
    return bytes(header) + (b"\x00" * pad0) + bytes(body)


def make_plist(bundle_id="com.example.demo", name="DemoApp", exe="DemoApp",
               version="1.2.3", build="42", min_os="16.0", dt_platform="iphonesimulator",
               binary=False):
    obj = {
        "CFBundleIdentifier": bundle_id,
        "CFBundleDisplayName": name,
        "CFBundleName": name,
        "CFBundleExecutable": exe,
        "CFBundleShortVersionString": version,
        "CFBundleVersion": build,
        "MinimumOSVersion": min_os,
        "UIDeviceFamily": [1, 2],
    }
    if dt_platform:
        obj["DTPlatformName"] = dt_platform
    return plistlib.dumps(obj, fmt=plistlib.FMT_BINARY if binary else plistlib.FMT_XML)


def write_ipa(path, app_name, plist_bytes, exe_name, exe_bytes, extra_entries=()):
    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr(f"Payload/{app_name}.app/Info.plist", plist_bytes)
        zf.writestr(f"Payload/{app_name}.app/{exe_name}", exe_bytes)
        for member, content in extra_entries:
            zf.writestr(member, content)


def write_app_zip(path, app_name, plist_bytes, exe_name, exe_bytes, macosx_junk=False):
    with zipfile.ZipFile(path, "w") as zf:
        if macosx_junk:
            zf.writestr(f"__MACOSX/{app_name}.app/Info.plist", b"junk")
        zf.writestr(f"{app_name}.app/Info.plist", plist_bytes)
        zf.writestr(f"{app_name}.app/{exe_name}", exe_bytes)


def write_app_dir(path, plist_bytes, exe_name, exe_bytes):
    path.mkdir(parents=True, exist_ok=True)
    (path / "Info.plist").write_bytes(plist_bytes)
    exe = path / exe_name
    exe.write_bytes(exe_bytes)
    exe.chmod(0o755)


def check_archive_parsing(tmp):
    # 1. Simulator arm64 (.app dir, .app.zip with __MACOSX junk, and .ipa)
    sim_arm64 = build_macho_64(CPU_TYPE_ARM64, platform=7, minos=(16, 4, 0), cryptid=0)
    plist_xml = make_plist(bundle_id="com.example.sim", name="SimDemo", exe="SimDemo",
                           dt_platform="iphonesimulator", binary=False)
    app_dir = tmp / "SimDemo.app"
    write_app_dir(app_dir, plist_xml, "SimDemo", sim_arm64)
    app_zip = tmp / "SimDemo.app.zip"
    write_app_zip(app_zip, "SimDemo", plist_xml, "SimDemo", sim_arm64, macosx_junk=True)
    sim_ipa = tmp / "SimDemo.ipa"
    write_ipa(sim_ipa, "SimDemo", plist_xml, "SimDemo", sim_arm64)

    for target, expected_fmt in ((app_dir, "app"), (app_zip, "app.zip"), (sim_ipa, "ipa")):
        info = ios_archive.inspect_archive(target, host_os="darwin", host_arch="arm64")
        assert info["format"] == expected_fmt, info
        assert info["bundleId"] == "com.example.sim", info
        assert info["displayName"] == "SimDemo", info
        assert info["version"] == "1.2.3" and info["buildVersion"] == "42", info
        assert info["minOsVersion"] == "16.0", info
        assert info["architectures"] == ["arm64"], info
        assert info["iosTarget"] == "simulator", info
        assert info["encrypted"] is False, info
        assert info["recommendedBackend"] == "coresim", info
        assert info["supported"] is True and info["hostSupported"] is True, info

    # 2. Legacy LC_VERSION_MIN_IPHONEOS simulator x86_64
    sim_x64 = build_macho_64(CPU_TYPE_X86_64, platform=None, minos=(15, 2, 0), use_version_min=True, include_enc=False)
    sim_x64_zip = tmp / "LegacySim.app.zip"
    plist_no_minos = plistlib.dumps({
        "CFBundleIdentifier": "com.example.legacy",
        "CFBundleName": "Legacy",
        "CFBundleExecutable": "Legacy",
        "DTPlatformName": "iphonesimulator",
    })
    write_app_zip(sim_x64_zip, "Legacy", plist_no_minos, "Legacy", sim_x64)
    info = ios_archive.inspect_archive(sim_x64_zip, host_os="darwin", host_arch="arm64")
    assert info["architectures"] == ["x86_64"] and info["iosTarget"] == "simulator", info
    assert info["minOsVersion"] == "15.2" and info["recommendedBackend"] == "coresim", info

    # 3. Unencrypted device arm64 .ipa with Apple binary plist (bplist00)
    dev_arm64 = build_macho_64(CPU_TYPE_ARM64, platform=2, minos=(17, 0, 0), cryptid=0)
    plist_bin = make_plist(bundle_id="com.example.device", name="DevDemo", exe="DevDemo",
                           min_os="17.0", dt_platform="iphoneos", binary=True)
    assert plist_bin.startswith(b"bplist00")
    dev_ipa = tmp / "DevDemo.ipa"
    write_ipa(dev_ipa, "DevDemo", plist_bin, "DevDemo", dev_arm64)
    info_mac = ios_archive.inspect_archive(dev_ipa, host_os="darwin", host_arch="arm64")
    assert info_mac["bundleId"] == "com.example.device", info_mac
    assert info_mac["iosTarget"] == "device" and info_mac["encrypted"] is False, info_mac
    assert info_mac["recommendedBackend"] == "uikitmac" and info_mac["hostSupported"] is True, info_mac
    info_intel = ios_archive.inspect_archive(dev_ipa, host_os="darwin", host_arch="x86_64")
    assert info_intel["recommendedBackend"] == "uikitmac" and info_intel["hostSupported"] is False, info_intel
    info_linux = ios_archive.inspect_archive(dev_ipa, host_os="linux", host_arch="x86_64")
    assert "experimental runner" in info_linux["hostNote"], info_linux
    assert info_linux["recommendedBackend"] == "uikitmac" and info_linux["hostSupported"] is False, info_linux

    # 4. FairPlay-encrypted device arm64 .ipa
    enc_arm64 = build_macho_64(CPU_TYPE_ARM64, platform=2, minos=(17, 0, 0), cryptid=1)
    enc_ipa = tmp / "Encrypted.ipa"
    write_ipa(enc_ipa, "Encrypted", plist_bin, "DevDemo", enc_arm64)
    info_enc = ios_archive.inspect_archive(enc_ipa, host_os="darwin", host_arch="arm64")
    assert info_enc["encrypted"] is True and info_enc["supported"] is False, info_enc
    assert info_enc["recommendedBackend"] == "unsupported", info_enc
    assert "FairPlay" in info_enc["reason"], info_enc

    # 5. Universal FAT (32-bit fat_arch) simulator arm64 + x86_64
    fat_sim = build_fat([
        (CPU_TYPE_ARM64, 0, sim_arm64),
        (CPU_TYPE_X86_64, 3, build_macho_64(CPU_TYPE_X86_64, platform=7, minos=(16, 4, 0))),
    ], fat64=False)
    fat_zip = tmp / "UniversalSim.app.zip"
    write_app_zip(fat_zip, "UniversalSim", plist_xml, "SimDemo", fat_sim)
    info_fat = ios_archive.inspect_archive(fat_zip)
    assert info_fat["isFat"] is True and info_fat["architectures"] == ["arm64", "x86_64"], info_fat
    assert info_fat["recommendedBackend"] == "coresim", info_fat

    # 6. Universal FAT64 device arm64 + arm64e
    fat64_dev = build_fat([
        (CPU_TYPE_ARM64, 0, dev_arm64),
        (CPU_TYPE_ARM64, 2, build_macho_64(CPU_TYPE_ARM64, cpu_subtype=2, platform=2, minos=(17, 0, 0))),
    ], fat64=True)
    fat64_ipa = tmp / "UniversalDev64.ipa"
    write_ipa(fat64_ipa, "UniversalDev64", plist_bin, "DevDemo", fat64_dev)
    info_fat64 = ios_archive.inspect_archive(fat64_ipa)
    assert info_fat64["isFat"] is True and info_fat64["architectures"] == ["arm64", "arm64e"], info_fat64
    assert info_fat64["recommendedBackend"] == "uikitmac", info_fat64

    # 7. Unsupported 32-bit armv7-only device IPA
    armv7 = build_macho_32(CPU_TYPE_ARM)
    armv7_ipa = tmp / "Old32.ipa"
    write_ipa(armv7_ipa, "Old32", plist_bin, "DevDemo", armv7)
    info_32 = ios_archive.inspect_archive(armv7_ipa)
    assert info_32["architectures"] == ["armv7"] and info_32["recommendedBackend"] == "unsupported", info_32

    # 8. Corrupt archives & Java .class 0xcafebabe collision
    bad_zip = tmp / "Corrupt.ipa"
    bad_zip.write_bytes(b"not a zip at all")
    try:
        ios_archive.inspect_archive(bad_zip)
        raise AssertionError("expected BadZipFile")
    except zipfile.BadZipFile:
        pass

    class_magic_ipa = tmp / "JavaClass.ipa"
    java_class_bytes = struct.pack(">II", 0xCAFEBABE, 0x00000041) + b"\x00" * 64
    write_ipa(class_magic_ipa, "Bad", plist_xml, "SimDemo", java_class_bytes)
    try:
        ios_archive.inspect_archive(class_magic_ipa)
        raise AssertionError("expected ValueError on Java class 0xcafebabe")
    except ValueError as exc:
        assert "FAT" in str(exc) or "Mach-O" in str(exc), exc

    # 9. Zip-slip & symlink escape protection
    for label, bad_name in (("dotdot", "Payload/Evil.app/../../escape.txt"),
                            ("abs", "/etc/passwd"),
                            ("backslash", "Payload\\Evil.app\\Info.plist")):
        slip_ipa = tmp / f"slip_{label}.ipa"
        write_ipa(slip_ipa, "Evil", plist_xml, "SimDemo", sim_arm64,
                  extra_entries=[(bad_name, b"pwn")])
        try:
            ios_archive.inspect_archive(slip_ipa)
            raise AssertionError(f"expected ValueError for zip-slip {label}")
        except ValueError:
            pass

    sym_ipa = tmp / "slip_symlink.ipa"
    with zipfile.ZipFile(sym_ipa, "w") as zf:
        zf.writestr("Payload/Evil.app/Info.plist", plist_xml)
        zf.writestr("Payload/Evil.app/SimDemo", sim_arm64)
        zi = zipfile.ZipInfo("Payload/Evil.app/escape_link")
        zi.external_attr = (stat.S_IFLNK | 0o777) << 16
        zf.writestr(zi, "../../../outside.txt")
    try:
        ios_archive.inspect_archive(sym_ipa)
        raise AssertionError("expected ValueError for escaping symlink")
    except ValueError as exc:
        assert "symlink" in str(exc), exc

    # 10. Damaged, encrypted and oversized members are refused with ValueError, and as exit 2 without a traceback.
    good = tmp / "Good.ipa"
    write_ipa(good, "DevDemo", plist_bin, "DevDemo", dev_arm64)
    central = good.read_bytes().index(b"PK\x01\x02")

    def patched(name, *patches):
        raw = bytearray(good.read_bytes())
        for off, value in patches:
            raw[off:off + 2] = struct.pack("<H", value)
        path = tmp / name
        path.write_bytes(raw)
        return path

    huge_plist = tmp / "HugePlist.ipa"
    with zipfile.ZipFile(huge_plist, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("Payload/DevDemo.app/Info.plist", plist_xml + b" " * ios_archive.MAX_PLIST_BYTES)
        zf.writestr("Payload/DevDemo.app/DevDemo", dev_arm64)
    for bad in (patched("PasswordZip.ipa", (6, 1), (central + 8, 1)),
                patched("ZipVersion.ipa", (central + 6, 90)),
                patched("ZipMethod.ipa", (8, 9), (central + 10, 9)),
                patched("BadDeflate.ipa", (8, 8), (central + 10, 8)),
                huge_plist):
        try:
            ios_archive.inspect_archive(bad)
            raise AssertionError(f"expected ValueError for {bad.name}")
        except ValueError:
            pass
        r = subprocess.run([sys.executable, str(ROOT / "scripts/ios_archive.py"), "--backend", str(bad)],
                           capture_output=True, text=True)
        assert r.returncode == 2 and r.stderr.startswith("ios_archive: ") and "Traceback" not in r.stderr, (bad, r)

    # 11. Info.plist values of an unexpected type
    odd_plist = plistlib.dumps({
        "CFBundleIdentifier": "com.example.odd",
        "CFBundleDisplayName": ["not", "a", "string"],
        "CFBundleName": "Odd",
        "CFBundleExecutable": "Odd",
        "DTPlatformName": 7,
        "UIDeviceFamily": ["1", "2", "tv", True],
    })
    odd_ipa = tmp / "Odd.ipa"
    write_ipa(odd_ipa, "Odd", odd_plist, "Odd",
              build_macho_64(CPU_TYPE_ARM64, platform=None, use_version_min=True, include_enc=False))
    info_odd = ios_archive.inspect_archive(odd_ipa)
    assert info_odd["displayName"] == "Odd" and info_odd["dtPlatformName"] is None, info_odd
    assert info_odd["deviceFamilies"] == [1, 2] and info_odd["recommendedBackend"] == "uikitmac", info_odd

    # safe_extract_zip succeeds on clean archive
    out_dir = tmp / "extracted"
    ios_archive.safe_extract_zip(sim_ipa, out_dir)
    assert (out_dir / "Payload/SimDemo.app/Info.plist").is_file()

    return {
        "app_dir": app_dir,
        "app_zip": app_zip,
        "sim_ipa": sim_ipa,
        "dev_ipa": dev_ipa,
        "enc_ipa": enc_ipa,
        "fat_zip": fat_zip,
        "bad_zip": bad_zip,
    }


def check_compat_cli(fixtures, tmp):
    launcher = str(ROOT / "apksim")

    def run(*args):
        return subprocess.run([launcher, "compat", *args], capture_output=True, text=True, cwd=tmp)

    # Simulator .app.zip (JSON + human)
    r = run("--json", str(fixtures["app_zip"]))
    assert r.returncode == 0, r
    rep = json.loads(r.stdout)
    assert rep["platform"] == "ios" and rep["bundleId"] == "com.example.sim", rep
    assert rep["recommendedBackend"] == "coresim" and rep["supported"] is True, rep
    findings = {f["check"]: f for f in rep["findings"]}
    assert findings["encryption"]["status"] == "supported", findings
    assert findings["backend"]["status"] == "supported", findings
    if sys.platform != "darwin":
        assert findings["host"]["status"] == "partial", findings

    r_txt = run(str(fixtures["app_dir"]))
    assert r_txt.returncode == 0 and "com.example.sim" in r_txt.stdout and "coresim" in r_txt.stdout, r_txt

    # Unencrypted device .ipa
    r = run("--json", str(fixtures["dev_ipa"]))
    assert r.returncode == 0, r
    rep = json.loads(r.stdout)
    assert rep["recommendedBackend"] == "uikitmac" and rep["iosTarget"] == "device", rep

    # FairPlay-encrypted .ipa
    r = run("--json", str(fixtures["enc_ipa"]))
    assert r.returncode == 0, r
    rep = json.loads(r.stdout)
    assert rep["encrypted"] is True and rep["recommendedBackend"] == "unsupported", rep
    findings = {f["check"]: f for f in rep["findings"]}
    assert findings["encryption"]["status"] == "likely blocker" and "FairPlay" in findings["encryption"]["message"], findings

    # Universal FAT .app.zip
    r = run("--json", str(fixtures["fat_zip"]))
    assert r.returncode == 0, r
    rep = json.loads(r.stdout)
    assert rep["isFat"] is True and rep["architectures"] == ["arm64", "x86_64"], rep

    # Corrupt .ipa returns exit 2 without traceback
    r = run("--json", str(fixtures["bad_zip"]))
    assert r.returncode == 2 and not r.stdout and "Traceback" not in r.stderr, r

    # Non-.app directory still hits existing Android split-folder error
    r = run(str(tmp))
    assert r.returncode == 2 and "compat scans one APK" in r.stderr, r


def check_launcher_routing(fixtures, tmp):
    launcher = str(ROOT / "apksim")

    # 1. On Linux without APKSIM_IOS_RUNNER: clear actionable error (exit 2)
    if sys.platform != "darwin":
        env = os.environ.copy()
        env.pop("APKSIM_IOS_RUNNER", None)
        r = subprocess.run([launcher, "--headless", str(fixtures["dev_ipa"])],
                           capture_output=True, text=True, env=env, cwd=tmp)
        assert r.returncode == 2, r
        assert "macOS" in r.stderr and "apksim compat" in r.stderr and "apksim beam" in r.stderr, r.stderr
        assert "Unencrypted arm64 device and simulator builds" in r.stderr and "Objective-C" not in r.stderr, r.stderr

    # 2. With APKSIM_IOS_RUNNER override: verify all flags & env vars forwarded cleanly
    mock_runner = tmp / "mock_ios_runner.py"
    mock_runner.write_text(
        "#!/usr/bin/env python3\n"
        "import json, os, sys\n"
        "print(json.dumps({\n"
        "    'argv': sys.argv[1:],\n"
        "    'root': os.environ.get('APKSIM_ROOT'),\n"
        "    'state': os.environ.get('APKSIM_STATE'),\n"
        "}))\n"
    )
    mock_runner.chmod(0o755)
    fake_ca = tmp / "ca.pem"
    fake_ca.write_text("-----BEGIN CERTIFICATE-----\nFAKE\n-----END CERTIFICATE-----\n")

    env = os.environ.copy()
    env["APKSIM_IOS_RUNNER"] = str(mock_runner)
    env["APKSIM_NO_DEFAULTS"] = "1"
    env["APKSIM_DEVICE_PROFILE"] = ""

    r = subprocess.run([
        launcher,
        "--ios-backend", "coresim",
        "--ios-profile", "full",
        "--ios-keep", "push,photos",
        "--ios-device", "iPhone 16 Pro",
        "--ios-net-proxy", "127.0.0.1:8888",
        "--ios-ca-cert", str(fake_ca),
        "--control", "auto",
        "--headless",
        "--fresh",
        "--appearance", "dark",
        "--locale", "fr-FR",
        "--timezone", "America/New_York",
        "--clock", "freeze 2026-01-01T09:41:00Z",
        "--location", "37.77,-122.41",
        "--max-fps", "60",
        "--permissions", "grant",
        "--biometrics", "auto",
        str(fixtures["app_zip"]),
    ], capture_output=True, text=True, env=env, cwd=tmp)
    assert r.returncode == 0, r
    got = json.loads(r.stdout)
    argv = got["argv"]
    assert got["root"] == str(ROOT), got
    assert got["state"], got
    assert argv[-1] == str(fixtures["app_zip"]), argv
    for pair in (
        ("--ios-backend", "coresim"),
        ("--ios-profile", "full"),
        ("--ios-keep", "push,photos"),
        ("--ios-device", "iPhone 16 Pro"),
        ("--ios-net-proxy", "127.0.0.1:8888"),
        ("--ios-ca-cert", str(fake_ca)),
        ("--control", "auto"),
        ("--appearance", "dark"),
        ("--locale", "fr-FR"),
        ("--timezone", "America/New_York"),
        ("--clock", "freeze 2026-01-01T09:41:00Z"),
        ("--location", "37.77,-122.41"),
        ("--max-fps", "60"),
        ("--permissions", "grant"),
        ("--biometrics", "auto"),
    ):
        idx = argv.index(pair[0])
        assert argv[idx + 1] == pair[1], (pair, argv)
    assert "--headless" in argv and "--fresh" in argv, argv

    # Plugins of the Linux runner: in order, a folder made absolute, and never for a beamed instance or an Android app
    plugins = ["--plugin", "opengl", "--plugin", "./web/engine", "--plugin", "/opt/video"]
    r = subprocess.run([launcher, *plugins, str(fixtures["app_zip"])], capture_output=True, text=True, env=env, cwd=tmp)
    assert r.returncode == 0, r
    argv = json.loads(r.stdout)["argv"]
    got = [argv[i + 1] for i, a in enumerate(argv) if a == "--plugin"]
    assert [os.path.realpath(p) if "/" in p else p for p in got] == ["opengl", os.path.realpath(tmp / "web/engine"), os.path.realpath("/opt/video")], argv
    assert got[1].startswith("/"), argv
    r = subprocess.run([launcher, *plugins, str(fixtures["app_zip"])], capture_output=True, text=True, env={**env, "APKSIM_BEAM_SANDBOX": "1"}, cwd=tmp)
    assert r.returncode == 2 and "--plugin is for local launches only" in r.stderr and not r.stdout, r

    # Trailing slash on .app directory; --ios-profile is omitted by default so coresim defaults to diet
    # for pooled simulators while preserving external --ios-udid simulators' daemon config.
    r = subprocess.run([launcher, str(fixtures["app_dir"]) + "/"],
                       capture_output=True, text=True, env=env, cwd=tmp)
    assert r.returncode == 0, r
    got = json.loads(r.stdout)
    assert got["argv"][-1] == str(fixtures["app_dir"]), got
    assert "--ios-backend" in got["argv"] and got["argv"][got["argv"].index("--ios-backend") + 1] == "auto", got
    assert "--ios-profile" not in got["argv"], got

    # Explicit --ios-profile, --ios-udid, and --ios-device-set forwarding
    custom_set = tmp / "custom-sim-set"
    r = subprocess.run([launcher, "--ios-profile", "diet", "--ios-udid", "11111111-2222-3333-4444-555555555555",
                        "--ios-device-set", str(custom_set), str(fixtures["app_dir"])],
                       capture_output=True, text=True, env=env, cwd=tmp)
    assert r.returncode == 0, r
    got = json.loads(r.stdout)
    assert got["argv"][got["argv"].index("--ios-profile") + 1] == "diet", got
    assert got["argv"][got["argv"].index("--ios-backend") + 1] == "coresim", got
    assert got["argv"][got["argv"].index("--ios-udid") + 1] == "11111111-2222-3333-4444-555555555555", got
    assert got["argv"][got["argv"].index("--ios-device-set") + 1] == str(custom_set), got
    r = subprocess.run([launcher, "--ios-device-set", str(custom_set), str(fixtures["app_dir"])],
                       capture_output=True, text=True, env={**env, "APKSIM_BEAM_SANDBOX": "1"}, cwd=tmp)
    assert r.returncode == 2 and "--ios-device-set is for local launches only" in r.stderr, r

    # Options only the Android runtime implements: refused when the run would not be what was asked for, else named
    har = tmp / "x.har"
    har.write_text("{}")
    for refused in (["--instrument", str(tmp / "test.apk")], ["--network", "replay", str(har)]):
        r = subprocess.run([launcher, *refused, str(fixtures["app_zip"])],
                           capture_output=True, text=True, env=env, cwd=tmp)
        assert r.returncode == 2 and not r.stdout and refused[0] in r.stderr, (refused, r)
    r = subprocess.run([launcher, "--headless", "--no-autofill", "--audio", "off", "--setting", "secure:tok=s3cret",
                        "--network-profile", "offline", str(fixtures["app_zip"])],
                       capture_output=True, text=True, env=env, cwd=tmp)
    assert r.returncode == 0 and "--headless" in json.loads(r.stdout)["argv"], r
    args = json.loads(r.stdout)["argv"]
    assert args[args.index("--audio") + 1] == "off", args
    assert "without effect on an iOS app: setting networkProfile" in r.stderr and "audio" not in r.stderr, r.stderr
    assert "s3cret" not in r.stderr and "headless" not in r.stderr and "noAutofill" not in r.stderr, r.stderr
    r = subprocess.run([launcher, "--headless", str(fixtures["app_zip"])],
                       capture_output=True, text=True, env=env, cwd=tmp)
    assert r.returncode == 0 and "without effect" not in r.stderr, r

    # Validation errors on bad iOS flags
    for bad_args in (
        ["--ios-backend", "bogus", str(fixtures["dev_ipa"])],
        ["--ios-profile", "ultra", str(fixtures["dev_ipa"])],
        ["--ios-keep", "photos; rm", str(fixtures["dev_ipa"])],
        ["--ios-net-proxy", "not-a-host-port", str(fixtures["dev_ipa"])],
        ["--ios-ca-cert", str(tmp / "missing.pem"), str(fixtures["dev_ipa"])],
        ["--ios-backend", "coresim", str(tmp / "not-ios.apk")],
        ["--plugin", "opengl", str(tmp / "not-ios.apk")],
        [str(tmp / "missing.ipa")],
    ):
        r = subprocess.run([launcher, *bad_args], capture_output=True, text=True, env=env, cwd=tmp)
        assert r.returncode == 2, (bad_args, r)


def main():
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        fixtures = check_archive_parsing(tmp)
        check_compat_cli(fixtures, tmp)
        check_launcher_routing(fixtures, tmp)
    print("ios-compat-check: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
