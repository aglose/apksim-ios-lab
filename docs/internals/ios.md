# iOS backends, protocol compatibility and proxy bridge

Agent reference notes, moved out of AGENTS.md so they are read only when needed. A section another doc or a
code comment cites as `AGENTS.md "Name"` is in one of these files: AGENTS.md's index says which.

## Architecture overview
iOS support keeps the `apksim` name, CLI surface, `--control` TCP protocol, and binary `stream` wire format
unchanged (`docs/internals/ios-protocol.md`), delegating execution to out-of-process macOS runners while
reusing the existing Java `serve`, `beam`, `net`, and Python tooling layers:

- **Launcher dispatch (`apksim`):** Detects `.ipa`, `.app`, and `.app.zip` targets without adding forks to the
  Android warm-launch hot path. Parses `--ios-backend auto|coresim|uikitmac`, `--ios-profile diet|full`,
  `--ios-device NAME`, `--ios-net-proxy HOST:PORT`, and `--ios-ca-cert PATH` (all rows tracked in
  `scripts/launch-options.tsv` for `check-launch-options.py`). Exports `APKSIM_ROOT` and `APKSIM_STATE` and
  `exec`s `APKSIM_IOS_RUNNER` if set, otherwise `work/runtime/apksim-ios-coresim` or
  `work/runtime/apksim-ios-uikitmac` on Darwin, or exits 2 with a Linux guidance message.
- **Archive inspection (three consistent parsers):** `scripts/ios_archive.py` (used by `scripts/compat.py`,
  `scripts/ios_mock_runner.py`, and `scripts/crawl.py`), `dev.apksim.ios.IosArchive` (pure Java, zero extra
  dependencies, used by `Catalog`/`Serve`), and `native/ios/common/ios_archive.m` (Objective-C, shared by both
  macOS runners). All three parse XML and Apple binary `bplist00` `Info.plist`, inspect thin 32/64-bit and
  universal FAT/FAT64 Mach-O headers (`LC_BUILD_VERSION`, `LC_VERSION_MIN_IPHONEOS`, `LC_ENCRYPTION_INFO`,
  `LC_ENCRYPTION_INFO_64`), enforce zip-slip and symlink-escape checks, and classify `coresim` (unencrypted
  `simulator` slice), `uikitmac` (unencrypted `arm64` `device` slice), or `unsupported` (FairPlay `cryptid != 0`,
  missing `arm64`, or non-iOS binary).

## Shared native core (`native/ios/common/`)
Compiled with `-fobjc-arc` and Mac Catalyst compatibility (`-target arm64-apple-ios15.0-macabi` for the
`uikitmac` shim, standard macOS arm64 for `coresim` and `uikitmac` launcher): uses `posix_spawn` +
`*_NSGetEnviron()`, never `NSTask` or AppKit, so both runners share one implementation.

- `ios_protocol.h` / `ios_protocol.c` (pure C): multi-connection loopback `--control` TCP server (`TCP_NODELAY`),
  `Control.admit` HTTP/CSRF guard (silent close on `HTTP/\d`), `--control-token-file` auth, immediate
  `[apksim] control port <N>` stderr announcement, `<STATE>/tmp/<PID>/{control.port,launch.info}` discovery
  files for `ctl.py`, and the exact `FrameStream.java` binary `stream` wire protocol (24-byte big-endian
  prefix/header, `h264` flag `0`/`1`/`2` settled PNG still, `jpeg`, `key`, `pace MS`, `bitrate KBPS`,
  `viewport W H` packing, duplicate-frame suppression, and 2× 120 ms post-motion refinements).
- `ios_encoder.h` / `ios_encoder.m`: VideoToolbox H.264 encoder (adapting `native/h264enc.m` patterns with
  dynamic bitrate updates and forced keyframes), CoreGraphics/ImageIO JPEG and opaque RGB PNG encoders, and
  whole-factor BGRA downscaling (`apksim_scale_bgra`).
- `ios_archive.h` / `ios_archive.m`: shell-free `posix_spawn` helper (`apksim_spawn_exec`), Mach-O inspector,
  `Info.plist` reader, zip-slip/symlink-safe extractor, and atomic container ZIP packer/unpacker for
  `export-data` / `import-data`.

## Diet Headless CoreSimulator (`native/ios/coresim/`)
Builds `work/runtime/apksim-ios-coresim` via `scripts/build-native.sh` on Darwin for `iphonesimulator` bundles.
All private Apple frameworks (`CoreSimulator`, `SimulatorKit`, `IndigoHID`, `AXPTranslator`) are loaded at run
time via `dlopen`/`dlsym` or `NSClassFromString` so standard Xcode CLT clang compiles cleanly without private
SDK headers. All subprocess invocations (`xcrun simctl`) use explicit `posix_spawn` argv arrays (zero shell
interpolation).

- **Warm pool (`sim_pool.h/.m`):** Reuses a headless simulator under `<STATE>/ios/pool` without launching
  `Simulator.app`, installs/launches the unpacked `.app`, and clears app data on `--fresh`.
- **Diet profile (`sim_diet.h/.m`, `--ios-profile diet` default):** Enumerates currently loaded `launchd_sim`
  jobs once via `simctl spawn <udid> launchctl list` and boots out matching non-essential daemons in parallel
  (non-fatal per daemon, version-tolerant):
  - Spotlight & proactive: `corespotlightd`, `spotlightknowledged`, `parsec-fbf`, `parsecd`, `suggestd`,
    `proactiveeventtrackerd`
  - Siri & Apple Intelligence/ML: `assistantd`, `assistant_service`, `siriactionsd`, `siriknowledged`,
    `siriinferenced`, `SiriTTSTrainingAgent`, `intelligenceplatformd`, `intelligencecontextd`,
    `generativeexperiencesd`, `biomeagent`, `biomed`, `triald`, `duetexpertd`, `contextstored`, `coreduetd`
  - Photos & media analysis: `photolibraryd`, `photoanalysisd`, `assetsd`, `mediaanalysisd`, `cloudphotod`,
    `mlruntimed`
  - iCloud, CloudKit & store sync: `cloudd`, `bird`, `fileproviderd`, `ckdiscretionaryd`, `syncdefaultsd`,
    `amsaccountsd`, `itunesstored`, `appstored`, `akd`, `ProtectedCloudKeySyncing`
  - Mail, Messages & PIM: `imagent`, `imtransferagent`, `identityservicesd`, `calaccessd`, `remindd`,
    `email.maild`, `dataaccess.dataaccessd`, `contactsd`, `AddressBook.ContactsAccountsService`
  - Widgets, Health, Wallet, Maps & misc: `chronod`, `healthd`, `passd`, `homed`, `geod`, `weatherd`, `newsd`,
    `tipsd`, `mobiletimerd`, `routined`
  - Preserved intentionally: `SpringBoard`, `backboardd`, `runningboardd`, `lsd`, `containermanagerd`,
    `securityd`, `nsurlsessiond`, `mDNSResponder`, and accessibility services.
- **Framebuffer, input, accessibility & controls (`sim_capture`, `sim_input`, `sim_a11y`, `sim_controls`,
  `main.m`):**
  - Framebuffer attaches to the simulator's `IOSurface` via dynamically loaded CoreSimulator/SimulatorKit
    symbols at up to 60–120 fps, falling back automatically to `simctl io <udid> screenshot` if private symbols
    differ on newer macOS/Xcode versions.
  - Touch (`tap`, `swipe`, `drag`, `pinch`) and keyboard (`type`, `key`, `home`, `lock`) use dynamically loaded
    `IndigoHID` / `SimDeviceIO`.
  - `nodes`, `viewtree`, and `tap-text` query simulator accessibility via `AXPTranslator` (`dlopen`), formatted
    to match `Nodes.java` and `ViewTree.java`.
  - Controls drive `simctl` (`ui appearance`, `privacy`, `location`, `openurl`, `pbcopy`/`pbpaste`,
    `keychain add-root-cert` for `--ios-ca-cert`, `get_app_container` for `export-data`/`import-data`,
    `spawn log stream` for `logcat`).

## Single-process UIKitForMac (`native/ios/uikitmac/`)
Builds `work/runtime/apksim-ios-uikitmac` (macOS arm64 launcher) and `work/runtime/libapksim_ios_shim.dylib`
(Mac Catalyst `arm64-apple-ios15.0-macabi` injected dylib) for unencrypted `arm64` `PLATFORM_IOS` `.ipa`
bundles on Apple Silicon Macs:

- **Wrapper & cache (`wrapper.h/.m`):** Unpacks the `.ipa` via `ios_archive` (with zip-slip protection),
  creates the macOS iOS-on-Mac `Wrapper/<Name>.app` bundle and `WrappedBundle` symlink inside the app's cache
  slot keyed by a deterministic input stamp.
- **Entitlement sanitization & signing (`codesign.h/.m`):** Reads existing entitlements via `Security.framework`
  (`SecStaticCodeCreateWithPath`), strips restricted entitlements that fail ad-hoc signing (`aps-environment`,
  `com.apple.developer.associated-domains`, `com.apple.developer.icloud-*`, foreign `keychain-access-groups`,
  `application-identifier`), injects `com.apple.security.get-task-allow` and
  `com.apple.security.cs.disable-library-validation`, and ad-hoc signs frameworks/plugins/app bottom-up via
  `posix_spawn("/usr/bin/codesign", ...)`.
- **Direct launch (`launcher.m`):** Verifies Apple Silicon macOS host, passes configuration via `APKSIM_IOS_*`
  environment variables (`APKSIM_IOS_SHIM=1`, `APKSIM_IOS_CONTROL`, `APKSIM_IOS_NET_PROXY`,
  `APKSIM_IOS_CA_CERT`, etc.) and `DYLD_INSERT_LIBRARIES=<runtime>/libapksim_ios_shim.dylib`, forwards stderr
  so `[apksim] control port N` reaches callers, and cleans up on `SIGINT`/`SIGTERM`.
- **In-process shim (`shim_init.m`, `shim_capture.m`, `shim_input.m`, `shim_tree.m`, `shim_net.m`,
  `shim_controls.m`):**
  - Constructor activates only when `APKSIM_IOS_SHIM=1`; starts `ios_protocol` TCP server on a background queue.
  - `shim_capture.m`: `CADisplayLink` renders visible `UIWindow` presentation layers into a reusable BGRA
    `CGBitmapContext` on the main thread, uses fast FNV-1a pixel hashing for change detection, and feeds
    `ios_protocol` / `ios_encoder`.
  - `shim_input.m`: synthesizes `UITouch`/`UIEvent` via runtime ObjC selector checks with direct `UIWindow`
    hit-test / `UIControl` / `UIScrollView` / `UIResponder` (`UIKeyInput`/`UITextInput`) fallbacks on the main
    thread.
  - `shim_tree.m`: walks `UIWindowScene.windows` → `UIView` + `UIAccessibility` on the main thread, emitting
    exact `Nodes.java` and `ViewTree.java` formats for `nodes`, `viewtree`, and `tap-text`.
  - `shim_net.m`: swizzles `NSURLSessionConfiguration` (`defaultSessionConfiguration`,
    `ephemeralSessionConfiguration`, `connectionProxyDictionary` using string-literal CFNetwork keys compatible
    with Mac Catalyst) to route HTTP(S) through `APKSIM_IOS_NET_PROXY` and anchors PEM/DER certs from
    `APKSIM_IOS_CA_CERT` via `SecTrustSetAnchorCertificates`.
  - `shim_controls.m`: handles `appearance` (`overrideUserInterfaceStyle`), `open URL`, `clipboard`
    (`UIPasteboard`), `device`/`size`/`rotate`, `logcat`, `export-data`/`import-data`, `settle`, and `stats`
    (real Mach `task_vm_info` `phys_footprint`).

## Standalone network proxy (`dev.apksim.net.StandaloneProxy`)
Unlike `dev.apksim.net.Net` (static per-JVM state for Android instances), each `StandaloneProxy` owns isolated
`Conditions`, `Recording` (HAR record/replay), `DeviceCa` root CA (`ca.crt`), `TrafficCounters`, and sockets on
an ephemeral loopback HTTP/CONNECT port. `Session` starts one per iOS session when network inspection,
conditions, or recording is active, passes `--ios-net-proxy 127.0.0.1:<PORT> --ios-ca-cert <ca.crt>` to the
runner, and routes `network ...` commands to it.

## Serve, Beam and Python tooling compatibility
- `Catalog`, `Serve`, `Session`, `Beam`, `BeamStore`, `DeviceHandoff`, `SlotPack`, `serve.html`, `compare.html`:
  catalog `.ipa`/`.app.zip`/`.app` alongside APKs with `"platform": "ios"`, `"iosTarget"`, `"encrypted"`,
  `"bundleId"`, `"serverSupported"`, and `"beamSupported"`. On Linux without `APKSIM_IOS_RUNNER`, `Serve`
  catalogs iOS builds and returns structured `beamRequired` guidance so the browser offers **"Run on this Mac"**
  via `apksim beam`. `Session.check` allows iOS-safe commands (`home`, `lock`, `biometrics`, `appearance`,
  `locale`, `location`, `open`, `rotate`, `device`, `network`, etc.) while blocking host-path commands
  (`shot`, `export-data`, `import-data`).
- `scripts/ios_mock_runner.py`: stdlib-only Python mock runner implementing the full `ios-protocol.md`
  `--control` + binary `stream` wire protocol (standards-compliant baseline JFIF JPEG + RGB PNG encoders,
  optional synthetic Annex B H.264 + flag-2 PNG still mode via `APKSIM_IOS_MOCK_CODEC=h264`, HTTP/CSRF guard,
  `--control-token-file` auth, write leases, container `export-data`/`import-data` with zip-slip validation).
- `scripts/ctl.py`, `scripts/mcp.py`, `scripts/crawl.py`: lightweight updates to read `launch.info` iOS fields
  (`platform`, `backend`, `bundleId`), accept `.app` directory bundles alongside files, fall back to `display`
  when `config` lacks `mBounds`, allow `--ios-backend`/`--ios-profile`/`--ios-device` and `biometrics` in MCP,
  and skip Android-only `--jvm`/`android_id` flags when crawling iOS bundles.

## What was checked (Linux) vs. what still needs macOS verification
- **Checked on Linux (x86_64 devbox):**
  - `scripts/ios-compat-check.py` (Mach-O thin/FAT/FAT64, simulator/device, FairPlay encrypted, XML & binary
    plist, zip-slip rejection, `apksim compat`, launcher routing).
  - `scripts/ios-e2e-check.py` (`ios_mock_runner.py` directly and via `./apksim` with `APKSIM_IOS_RUNNER`,
    `drive.py`, `ctl.py`, `mcp.py` on `.app` directory, HTTP/CSRF guard, `--control-token-file`, JPEG/viewport
    and H.264/still binary `stream`, `shot`, `viewtree`, `tap-text`, `appearance`, `biometrics`,
    `export-data`/`import-data` + zip-slip rejection, and `Serve`/`Catalog` WebSocket session).
  - Pure-C compilation of `native/ios/common/ios_protocol.c` with `clang -Wall -Wextra -Werror`, Java
    compilation (`IosArchiveCheck`, `ServeIosCheck`, `scripts/build.sh`), `scripts/check-launch-options.py`,
    `bash -n apksim`, `bash -n scripts/build-native.sh`, and existing Python crawl checks.
- **Not yet run (requires Apple Silicon macOS with Xcode & iOS Simulator runtime):**
  - `scripts/build-native.sh` compiling `apksim-ios-coresim`, `apksim-ios-uikitmac`, and
    `libapksim_ios_shim.dylib` against the macOS + Mac Catalyst SDKs.
  - Real `coresim` boot, diet-mode `launchctl bootout` RAM measurements, `IOSurface` capture, `IndigoHID`
    touch/key injection, `AXPTranslator` accessibility queries, and `simctl keychain` proxy interception.
  - Real `uikitmac` `Wrapper/` bundle launch, entitlement sanitization + `codesign`, `DYLD_INSERT_LIBRARIES`
    loading on SIP-enabled Apple Silicon macOS, `CADisplayLink` capture, `UITouch` synthesis, and
    `NSURLSessionConfiguration` proxy swizzling.
  - Live browser `apksim serve` (Linux) → `apksim beam` (macOS) handoff with a real iOS `.ipa`/`.app.zip`.
