# iOS backends, protocol compatibility and proxy bridge

Agent reference notes, moved out of AGENTS.md so they are read only when needed. A section another doc or a
code comment cites as `AGENTS.md "Name"` is in one of these files: AGENTS.md's index says which.

## Architecture overview
iOS support keeps the `apksim` name, CLI surface, `--control` TCP protocol, and binary `stream` wire format
unchanged (`docs/internals/ios-protocol.md`), delegating execution to out-of-process macOS runners while
reusing the existing Java `serve`, `beam`, `net`, and Python tooling layers:

- **Launcher dispatch (`apksim`):** Detects `.ipa`, `.app`, and `.app.zip` targets without adding forks to the
  Android warm-launch hot path. Parses `--ios-backend auto|coresim|uikitmac`, `--ios-profile diet|full`, `--ios-keep LIST`,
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
- `ios_encoder_linux.c` (C, libc + libm + zlib): the same header without Apple's frameworks, for a runner built on
  Linux: baseline JPEG, PNG and the downscale. It has no H.264, so `ios_protocol.c` answers every codec list with
  `jpeg`. `build-native.sh` does not build it and `ios-native-syntax-check.py` leaves `*_linux.c` out.
- `ios_protocol_test.c`, `ios_encoder_linux_test.c`: the C tests of the two, run by `run-quick-checks.py` and
  `scripts/ios-encoder-linux-check.py`.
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
  `Simulator.app`, installs/launches the unpacked `.app`, and clears app data on `--fresh`. A run holds a `flock` on
  `run-<udid>.lock` there for as long as it uses the simulator, so two runs never share one.
  The two macOS E2E scripts each create a separate temporary pool. They wait for the control port for as long as the
  runner can take with every call at its limit, so that the runner gives up first and says what hung:
  `scripts/ios_limits.py` adds that up from `sim_limits.h`, which holds the limits for each step of a launch.
  Passing hosted Macs took 173 to 286 seconds for a cold start and 11 to 85 for a warm one.
- **Ready, and installs (`sim_install.h/.c`):** `simctl bootstatus` can report a boot as finished while the simulator
  does not answer yet: on hosted Macs, with a load average of 200 to 600, the calls after it (`launchctl list`,
  `terminate`) got no answer for up to a minute. After each boot the runner asks for `simctl listapps` until it gets an answer (60 s a question,
  180 s in all). If the simulator stays silent the runner logs a warning, tries the diet and install anyway and
  checks readiness again on the next run. An install has three attempts of 120 s. Only one that
  ended without a verdict (our time limit, or a signal) is made again, with a line in the log each time; when `simctl`
  itself refuses, its status and words are the error at once. `--fresh` removes no app from a simulator that this run
  created. On a reused simulator, if uninstall fails, `--fresh` proceeds only when a successful `listapps`
  returns a readable list without the app. A timeout cannot establish that the old data is gone.
  `scripts/ios-install-check.py` runs `sim_install_test.c` (this logic with a scripted `simctl`), and the
  functions of `sim_pool.m` around it against a stand-in `simctl` that hangs, dies or refuses. Not covered: a `simctl`
  that ends with a status because of a time limit of its own would count as a refusal; none was seen.
- **A launch behind Spotlight's:** the simulator starts apps one at a time, and after a first boot SpringBoard starts Spotlight by itself, at background
  priority. On a hosted Mac (3 CPUs, load average 200 to 500) that process got no CPU for up to some four minutes and stayed launchd's proxy
  (`xpcproxy_sim UIKitApplication:com.apple.Spotlight[...]`), and `simctl launch` waited behind it: 8 of 39 cold starts in a probe, with the diet and without.
  `end_stuck_spotlight` looks for such a proxy of this simulator 15 s into a launch and every 15 s after that, ends it and prints a warning. In the probe the
  app was spawned 4 s after that, in both cases. Not explained: 8 more starts were slow (25 to 72 s) before `simctl launch` began.
- **Launches and controls:** `simctl launch` took under 10 s on most hosted Macs, 79 s on one, and on one it never ended:
  it has two attempts of 120 s, again only when the first had no verdict (`--terminate-running-process` ends what that
  one may have started), and the log says whether the app had started. A control command has 50 s for all its
  `simctl` calls (`sim_pool_limit_calls`), because its clients wait 60 s, counted from its arrival: after 25 s behind another command the reply is `error: busy`. A command that
  starts the app again has 90 s more for that. The command-line clients wait 160 s for a relaunch and 280 s for
  `import-data`, which can also spend 120 s unzipping the container. The reply says how a failed call
  ended. The app's data folder is asked for once and kept, for `export-data` and `import-data`. Controls are not tried again: a `biometrics match` that hung may have arrived, and a second one would answer
  the next prompt. If an app does not confirm a network change, `network status` reports `unknown` for that mode or
  proxy. The change may still take effect, so restoring the old setting needs a reply too. A relaunch applies the
  settings requested for the next launch. For a certificate, the path in `network status` and the next launch
  comes from the same pool entry. Only a successful `simctl keychain add-root-cert` updates it. A timeout
  leaves the previous path in place and tells us nothing about the simulator keychain itself.
  `biometrics` posts what belongs together with one `notifyutil`, which works in the order of its arguments.
- **Failures say how:** `apksim_spawn_run` tells an exit status, a signal, our time limit and a program that never
  started apart and keeps what was said before the limit; `apksim_spawn_describe` puts that on one line, of a long answer the start and
  the end. Use
  `sim_pool_simctl_why` for a call whose failure anybody is told about.
- **Diet profile (`sim_diet.h/.c`, `--ios-profile diet` default):** 118 background services do not start. The list (`kServices`)
  has a group for each, which `--ios-keep` and the app turn on again: by a usage text in its `Info.plist`
  (`sim_diet_needed_by`), or by linking a framework whose screens ask for no permission (`sim_diet_needed_by_binary`, over the executable and its libraries).
  - **Before the boot:** `launchd_sim` reads its disable overrides when it starts, from a property list on the host,
    `/private/var/tmp/com.apple.CoreSimulator.SimDevice.<UDID>/disabled.plist` (label and boolean). `sim_diet_write_overrides` edits it while the
    simulator is off, so that the services are off in its very first boot too. Entries that are not ours stay, a file in another format is left
    alone. It is not to be read after a live change: launchd writes it some time later.
  - **After the boot:** one `launchctl list`. What still runs is stopped by one `launchctl unload -w` with the job files of all (4.8 s for 43
    services at a load average of 440, where a call each took 48 s and left 5 running), which writes the overrides as well, and what that leaves one
    by one. The line in the log counts from a list read afterwards. The next launch in the same boot asks nothing.
  - **`full` and more kept groups** restart a simulator that is up without them. `full` asks `launchctl print-disabled` whether any is left. Kept
    groups of a pooled simulator only grow, or two apps in turn would cost a boot each.
  - **A service that a boot needs:** with `nanoregistryd` disabled iOS 26.2 never ends its first boot (its data migration waits). Found by halves, twice;
    the rest of the list booted each time. For a runtime that needs another one: after 240 s the runner boots the simulator again with all services and stops
    them then, and remembers that for this simulator (`APKSIM_SIM_FULL_BOOT`).
  - **Wallpaper service.** Without PosterBoard, a change to dark appearance can crash SpringBoard while the app still returns its
    tree. The Mac E2E check taps again after changing appearance. Managed diet and full launches check the saved PosterBoard override even if macOS has cleared the temporary
    state file. They remove the disable entry before boot, restarting once if already booted. A preserved external profile skips this path.
  - **Found the hard way:** SpringBoard needs two of the services that look idle. Without `sleepd` it used 26 s of processor time in 25 s, for ever (0.3 s
    otherwise; two searches by halves in opposite order named it alone). With both off the E2E check failed 6 of 6 times. Without `PosterBoard` it
    crashed in its wallpaper code at a change to dark appearance: the E2E check failed 4 of 4 times without that service. With this list it passed 4 of 4,
    in turn with 4 of 4 of the release before. Measure SpringBoard's processor time and run that check when the list changes.
  - **Other runtimes:** iOS 18.5, 18.6, 26.0.1, 26.1 and 26.2 each booted twice with all 118 off from the first boot on, and SpringBoard stayed calm over three
    changes of appearance. Features were compared on 26.2 only.
  - **Measured** on macos-15 runners (3 CPUs, 7 GB, iOS 26.2, iPhone 17), arms interleaved, two machines, 6 or 7 starts each, median [range].
    These runs used the current service list before the one-time wallpaper repair was added.
    Memory is the `phys_footprint` of every process under `launchd_sim`, 45 s after the launch; load is the 1 minute average then.

    | first boot of a new simulator | memory MiB | processes | boot to running app s | pooled launch s | load |
    |---|---|---|---|---|---|
    | no diet | 3981 [3884-4133] | 260 | 199 [139-236] | 9.5 [5.4-23.4] | 453 |
    | 43 services, a call each (before) | 3884 [2730-4149] | 251 | 238 [177-251] | 5.6 [5.0-12.7] | 378 |
    | 43 services, one call | 2733 [2559-2891] | 193 | 224 [149-249] | 6.4 [4.6-11.7] | 286 |
    | this list, one call | 1584 [1524-1602] | 99 | 216 [147-274] | 5.4 [2.9-6.1] | 195 |
    | this list, before the boot (now) | 1309 [1301-1318] | 86 | 82 [56-91] | 3.8 [2.9-6.5] | 37 |

    | second boot of the same one | memory MiB | processes | boot to running app s | pooled launch s | load |
    |---|---|---|---|---|---|
    | no diet | 3255 [3092-3466] | 230 | 105 [79-279] | 6.3 [4.8-9.5] | 182 |
    | 43 services, a call each (before) | 2634 [2464-2825] | 184 | 112 [73-167] | 4.6 [2.6-9.7] | 130 |
    | 43 services, overrides kept | 2300 [1882-2319] | 160 | 69 [48-81] | 5.9 [3.0-11.8] | 113 |
    | this list, one call, then overrides kept | 1317 [1248-1345] | 86 | 51 [47-56] | 4.6 [2.9-6.2] | 66 |
    | this list, overrides kept (now) | 1299 [1292-1305] | 85 | 45 [33-51] | 3.5 [2.6-6.2] | 33 |
  - **Spotlight's start that blocks launches** (above): its proxy was seen in 2 of 7 first and 7 of 7 second boots without the diet, in as many with the 43
    services stopped by a call each, in 0 of 6 and 0 of 6 with those 43 in one call, in 1 of 6 and 0 of 6 with this list in one call, and in 0 of 6 and 0 of 6
    with this list off before the boot. The Spotlight app itself started in every arm. So the wait
    seems to go with the load after a boot; no single service was shown to cause it, and `end_stuck_spotlight` stays.
  - **Not off on purpose:** see `kAlwaysOn` and the comment above `kServices`; `geod` and `storekitd` too.
- **Framebuffer, input, accessibility & controls (`sim_capture`, `sim_input`, `sim_a11y`, `sim_controls`,
  `main.m`):**
  - Device selection (`sim_pool.m`) picks from the selected runtime's `supportedDeviceTypes` ranked by model
    generation (Xcode 26 lists device types newest-first; picking the tail picked incompatible legacy models). A name
    matches a type that has all its words (`iphone-pro`, `ipad-mini`), and plain `iphone` is the newest standard model.
  - Framebuffer capture probes `SimDeviceIO`'s `ioPorts` (port descriptor, descriptor `state`, consumer, and
    `SimDeviceFramebufferService`) for `IOSurface` (up to 60–120 fps), falling back automatically to
    `simctl io <udid> screenshot` if Xcode's private display selectors differ. `settle` then compares screenshots.
  - Touch (`tap`, `swipe`, `drag`, `pinch`) and keyboard (`type`, `key`, `home`, `lock`) dynamically resolve
    both legacy `SimDeviceLegacyHIDClient` and Xcode 26's Swift-mangled
    `SimulatorKit.SimDeviceLegacyHIDClient`, preferring SimulatorKit's `IndigoHIDMessageForMouseNSEvent`
    (target `0x32`) on Xcode 26 with a fallback to the 24-byte `mach_msg_header_t` + `0xa0`-byte
    `ApksimIndigoPayload` + 2-payload parent/child `ApksimIndigoTouchMessage` layout (guarded by
    `_Static_assert`).
  - `nodes`, `viewtree`, `activity`, and `tap-text` use the lightweight injected simulator helper dylib
    (`work/runtime/libapksim_ios_sim_shim.dylib`, built from `sim_shim.m` + `shim_tree.m` + `shim_net.m` for
    `arm64-apple-ios15.0-simulator` and loaded via `SIMCTL_CHILD_DYLD_INSERT_LIBRARIES`) for full live UIKit,
    SwiftUI (`accessibilityElements` + `accessibilityActivate`), and Compose accessibility trees plus 100%
    `--ios-net-proxy` interception (including `127.0.0.1` loopback URLs), falling back automatically to
    `AXPTranslator` (`dlopen`) when injection is unavailable (`activity` has no such fallback).
    `sim_app.c` asks the dylib. The control port opens when the app has a window, or after 30 s with a warning (10 s for
    `restart` and the like): before that `nodes` is empty and `activity` is `none`. An app whose main thread is busy gets
    10 s for each reply, then the reply is `error: the app did not answer in time`. It used to be 2 s, and then the
    fallback's answer, which without Simulator.app is one `AXApplication` of no size: a slow app looked like an app
    with an empty screen. `tap-text` is not tried another way then, because the app may still make the tap.
    For screen reads, `crawl.py` retries command errors up to twice. If a combined read fails while the app
    still answers, it can read `activity` and `nodes tree` separately or poll for a screen change. A failed
    read alone cannot establish that the app crashed. The crawler rejects empty or malformed trees.
    `ios-install-check.py` runs `sim_app_test.c`, with a stand-in for the dylib.
  - Controls drive `simctl` (`ui appearance`, `privacy` granting `location` + `location-always` alongside
    `all`, `location`, `biometrics`, `openurl`, `pbcopy`/`pbpaste`, `keychain add-root-cert` for
    `--ios-ca-cert`, `get_app_container` for `export-data`/`import-data`, `spawn log stream` for `logcat`).
    `sim_controls_apply_initial()` runs after `sim_pool_install_app()` and **before** `sim_pool_launch_app()`
    so initial permissions, GPS location, biometrics enrollment, appearance, locale, and timezone are active
    before the app's first frame. A simulator has no time zone of its own: the zone is `SIMCTL_CHILD_TZ` at each launch.
  - No mechanism is known here for `rotate` to landscape and `biometrics cancel`, so both answer an error.
  - At exit `apksim_server_destroy()` waits 4 s for commands that are still running. When it returns false one still
    uses the controls, the capture and the pool: `main.m` stops `logcat` and the app and calls `_exit()` with the run's
    status instead of freeing them.

## Single-process UIKitForMac (`native/ios/uikitmac/`)
Builds `work/runtime/apksim-ios-uikitmac` (macOS arm64 launcher) and `work/runtime/libapksim_ios_shim.dylib`
(Mac Catalyst `arm64-apple-ios15.0-macabi` injected dylib) for unencrypted `arm64` `PLATFORM_IOS` `.ipa`
bundles on Apple Silicon Macs:

- **Wrapper & cache (`wrapper.h/.m`):** Unpacks the `.ipa` via `ios_archive` (with zip-slip protection),
  creates the macOS iOS-on-Mac `Wrapper/<Name>.app` bundle and `WrappedBundle` symlink inside the app's cache
  slot keyed by a deterministic input stamp (`v3`: a file's size, times and inode; for an `.app` folder every file's
  path, size, time and mode, so a changed resource or framework is noticed). One launch of an app prepares at a time
  (`.prepare.lock`), and the launcher and the app hold a `flock` on the bundle and on the data folder they run from: a
  different build launched meanwhile gets `bundle-1`, and a second instance `data-1`, instead of replacing what a
  running app reads. A launch removes what a killed one left half prepared.
- **Mach-O platform rewrite, entitlement sanitization & signing (`codesign.h/.m`):** Reads existing
  entitlements via `Security.framework` (`SecStaticCodeCreateWithPath`), strips restricted entitlements that
  fail ad-hoc signing (`aps-environment`, every `com.apple.developer.*` and `com.apple.private.*`, foreign
  `keychain-access-groups`, `application-identifier`), injects
  `com.apple.security.get-task-allow`, `com.apple.security.cs.disable-library-validation`, and
  `com.apple.security.cs.allow-dyld-environment-variables`, rewrites `LC_BUILD_VERSION` `PLATFORM_IOS` (2)
  slices to `PLATFORM_MACCATALYST` (6) across all Mach-O files in the wrapped copy (with `/usr/bin/vtool`
  fallback for legacy `LC_VERSION_MIN_IPHONEOS` binaries) so SIP-enabled Apple Silicon macOS executes ad-hoc
  binaries without AMFI `SIGKILL` (exit 137) and matches `libapksim_ios_shim.dylib`'s Catalyst ABI, and
  ad-hoc signs embedded frameworks, plugins, and the app bundle bottom-up via `posix_spawn("/usr/bin/codesign", ...)`.
  A main executable that could not be rewritten (no `vtool`) fails the launch; it would be killed without a word.
- **Direct launch (`launcher.m`):** Verifies Apple Silicon macOS host, passes configuration via `APKSIM_IOS_*`
  environment variables (`APKSIM_IOS_SHIM=1`, `APKSIM_IOS_CONTROL`, `APKSIM_IOS_NET_PROXY`,
  `APKSIM_IOS_CA_CERT`, etc.) and `DYLD_INSERT_LIBRARIES=<runtime>/libapksim_ios_shim.dylib`, forwards stderr
  so `[apksim] control port N` reaches callers, and cleans up on `SIGINT`/`SIGTERM`.
- **In-process shim (`shim_init.m`, `shim_capture.m`, `shim_input.m`, `shim_tree.m`, `shim_net.m`,
  `shim_controls.m`):**
  - Constructor activates only when `APKSIM_IOS_SHIM=1` (unset immediately so child processes do not re-enter).
    Performs early LaunchServices check-in (`TransformProcessType` before `main()`) so `runningboardd` does
    not suspend apps whose early init touches `BGTaskScheduler` / `RunningBoardServices`. Network proxy
    swizzles, Metal capture hooks, runtime service hooks, and initial locale/timezone install before `main()`;
    binding the TCP control server is deferred until `UIApplicationDidFinishLaunchingNotification` /
    `UISceneDidActivateNotification` (after a brief ≤200 ms geometry settle poll, with a 1.5 s fallback) while
    holding an `NSProcessInfo` activity assertion (`NSActivityUserInitiatedAllowingIdleSystemSleep |
    NSActivityLatencyCritical`) so macOS RunningBoard's launch-time `Shutdown sockets (ALL)` does not defunct
    the listening socket.
  - `shim_capture.m`: `CADisplayLink` renders visible `UIWindow` presentation layers into a reusable BGRA
    `CGBitmapContext` on the main thread, swizzles `CAMetalLayer` (`nextDrawable`, `framebufferOnly=NO`) and
    all timed/immediate `MTLCommandBuffer` (`presentDrawable:`, `presentDrawable:atTime:`,
    `presentDrawable:afterMinimumDuration:`) / `CAMetalDrawable` (`present`, `presentAtTime:`,
    `presentAfterMinimumDuration:`) selectors to snapshot and composite GPU textures from Metal-backed views
    (`MTKView`, Compose Multiplatform/Skiko, `MKMapView`), plus `AVPlayer` (`play`/`replaceCurrentItemWithPlayerItem:`)
    and `AVPlayerLayer` (`AVPlayerItemVideoOutput` → `CVPixelBuffer`) compositing for live H.264/HLS video
    playback, uses fast FNV-1a pixel hashing for change detection,
    and feeds `ios_protocol` / `ios_encoder`. Headless / `--window hidden` keeps the `NSWindow` ordered-back at
    `alpha=0` with `ignoresMouseEvents=YES` (instead of `orderOut:`) so `CADisplayLink` continues driving
    Compose and Metal redraws.
  - `shim_input.m`: synthesizes `UITouch`/`UIEvent` via runtime ObjC selector checks (including iOS 26
    `setWindow:`/`setView:`/`setPhase:`/`setTimestamp:`/`setTapCount:`, `_addGestureRecognizersFromContainer:toTouch:`,
    direct `UIGestureRecognizer` delivery for Compose Multiplatform `CMPGestureRecognizer`, and
    `apksim_shim_tree_activate_swiftui_at()` for SwiftUI buttons) plus `UIWindow` hit-test / `UIControl` /
    `UIScrollView` / `UIResponder` (`UIKeyInput`/`UITextInput`) fallbacks on the main thread.
  - `shim_tree.m`: walks `UIWindowScene.windows` → `UIView` + `UIAccessibility` (`accessibilityElements` /
    `automationElements` for SwiftUI and Compose semantics) on the main thread, emitting exact `Nodes.java`
    and `ViewTree.java` formats for `nodes`, `viewtree`, and `tap-text`.
  - `shim_net.m`: swizzles `NSURLSessionConfiguration` (`defaultSessionConfiguration`,
    `ephemeralSessionConfiguration`, `connectionProxyDictionary` using string-literal CFNetwork keys compatible
    with Mac Catalyst) to route HTTP(S) through `APKSIM_IOS_NET_PROXY` and anchors PEM/DER certs from
    `APKSIM_IOS_CA_CERT` via `SecTrustSetAnchorCertificates`.
  - `shim_controls.m`: handles `appearance` (`overrideUserInterfaceStyle`), `open URL`, `clipboard`
    (`UIPasteboard`), `device`/`size`/`rotate`, `logcat`, `export-data`/`import-data`, `settle`, and `stats`
    (real Mach `task_vm_info` `phys_footprint`). `open` calls the scene delegate's `scene:openURLContexts:`, else the
    application delegate; `home`, `lock` and `resume` call the delegates' lifecycle methods and post the notifications,
    while UIKit's own state stays active. stderr goes through a pipe that a thread filters for `logcat`: a handler for
    `SIGABRT`, `SIGTRAP` and `SIGILL`, where the app has none, writes the rest of it out before the process dies.
    Interposes `SecItemAdd`/`CopyMatching`/`Update`/`Delete` into a per-slot `0600` `Library/apksim-keychain.plist`
    (eliminating `-34018` missing-entitlement failures on ad-hoc Catalyst apps while persisting across
    `export-data`/`import-data`). Installs pure-ObjC-runtime
    service hooks (via `NSClassFromString`, zero extra `-framework` link deps) for:
    - **CoreLocation (`CLLocationManager`):** `--location` and `location LAT LNG` deliver simulated GPS updates
      and authorization status without macOS TCC denial.
    - **LocalAuthentication (`LAContext`):** `--biometrics enrolled|unenrolled|auto` and
      `biometrics enroll|unenroll|auto|match|nomatch|cancel` resolve both pending and pre-queued auth prompts.
    - **CoreBluetooth (`CBCentralManager` / `CBManager`):** `bluetooth on|off|unauthorized|unsupported|status`
      (alias `ble`) broadcasts live `centralManagerDidUpdateState:` transitions.
    - **UserNotifications & Push:** `--permissions grant|deny` auto-resolves `UNUserNotificationCenter` auth;
      `registerForRemoteNotifications` delivers a deterministic 32-byte APNs token; `push JSON|key=val|TITLE BODY`
      delivers to both `UIApplicationDelegate` and `UNUserNotificationCenterDelegate` (`UNNotification`).
    - **Camera & Photo Picker:** `camera pattern|image PATH|off|status`, `pick FILE|cancel`, and
      `AVCaptureDevice` authorization intercept `UIImagePickerController` and `PHPickerViewController`
      (`NSItemProvider` + `PHPickerResult`) without blocking on macOS modals, and drive live 15 fps synthetic
      `CVPixelBuffer`/`CMSampleBuffer` frames into `AVCaptureSession` (`AVCaptureVideoDataOutput`) and
      `AVCaptureVideoPreviewLayer`.
    - **CoreMotion & Pedometer (`CMMotionManager`, `CMPedometer`):** `sensor accel|gyro|steps|shake`
      delivers live sensor samples and `UIEventSubtypeMotionShake`.
    - **HealthKit (`HKHealthStore`):** enables `+isHealthDataAvailable`, authorization, and
      `HKStatisticsQuery`/`HKSampleQuery` backed by `health steps|heart-rate|energy|distance|grant|deny`.

## iOS apps on Linux (`experimental/ios-linux-macho`)
It runs unencrypted arm64 builds, for a device or for the simulator, in Objective-C or Swift, with UIKit or SwiftUI. Its README has use, layout and tests,
`swift/SwiftUI/DESIGN.md` how SwiftUI is made and what of it is missing; this is what a session changing something near it needs to know.
- It speaks `ios-protocol.md` through the same `native/ios/common/ios_protocol.c` as the Mac runners (`backend=linux`), so
  a change there needs `ios_protocol_test.c`, and on Linux `tests/host.py` and `tests/control.py`.
- `APKSIM_IOS_RUNNER=.../apksim-ios-linux` puts it behind the launcher, `serve`, `mcp.py` and `crawl.py`;
  `scripts/ios-linux-e2e-check.py RUNNER` checks those with the two fixtures. The launcher never picks it by itself.
- `restart` replaces the process (`execve`): `apksim_server_handover()` stops each connection at the end of a line or
  frame, their sockets stay open across the exec, and `$APKSIM_RESUME` names a file with the device's state, the data
  slot's lock and those sockets. The process id stays, so `docker run` and `serve` see no exit. The new process answers the
  `restart` line once it has drawn. `tests/control.py` holds pipelined lines, streams, tokens and the slot lock to that.
- In `overlays/Network`, a UDP listener and its accepted connections share one `UDPPort` and its serial queue.
  Only the port reads from the socket or closes it. Its table holds weak connections so idle peers can go away.
  `CheckSockets` runs its UDP cases with `--no-network` on IPv4 and IPv6 loopback, including interleaved messages,
  port reuse after cancellation, and replies after stopping the listener. TCP and UDP source binding uses the
  same Darwin socket layer as other connections, including for the TCP hop to a configured proxy.
- `NSBundle.m` preserves the resource directory as `baseURL` for a lookup without a name or a list of URLs.
  A caller may use the directory itself. CheckFoundation checks it alongside the absolute URL of the named file.
  This follows a macOS Foundation probe. The corresponding iOS behavior is inferred.
- In `CGContext.m`, `CGContextSetAllowsAntialiasing` belongs to the context, while `CGContextSetShouldAntialias`
  follows save and restore. A pattern callback inherits both settings independently. CheckGraphics checks
  both orders on fills and clips, an override inside a tile, and the alpha of strokes and overlapping fills in
  a tinted pattern with gaps. The same drawing probes ran on macOS Quartz. A bisected pixel there had alpha 128, against
  136 with cairo. The checks distinguish a smooth edge from a hard one and allow that difference.
- Everything missing goes through `apx_gap()`; a test app fails on any gap its `check.py` does not list. Do not stub a
  method silently.
- Private methods of public classes start with `_apx`: an app's subclass or category with the same selector replaces them.
- `--xcuitest` runs the app in a child over inherited sockets. See `frameworks/System/XCTest/DESIGN.md` for the protocol and failure rules,
  `EVIDENCE.md` beside it for the public names and probes. `tests/fixtures/UITestApp.py` compares the same bundle with its recorded simulator outcomes.
- Checks, all in `tests/`: `host.py` and `control.py` (the host), `run.py` (every app), `all.py` (these three, `plugins.py` and `results.py` (the JUnit writer race), or one
  share of them: CI runs two shares on arm64 and three under emulation, balanced by `times.txt`, and the jobs `arm64` and `emulated` check that together they are every test), `monkey.py` (random input), `loader.py` and
  `resources.py` (damaged files), `websocket.py` (damaged frames), `bonjour.py` (services that change while others look), `headers.py` and `swift_sdk.py` (the headers), `layouts.py` (SwiftUI's layouts against an app from
  Xcode). `.github/workflows/ios-linux-macho.yml` runs them up to `bonjour.py`, and `headers.py` as part of the image;
  its Dockerfile compiles the frameworks and the apps of `thirdparty/` beside Swift's libraries, which keep little more than one core busy,
  and then builds as many of the test apps at once as there are cores (`APPS_AT_ONCE` of `build.py`: four at once on three cores took 87 s instead of 190, and made the same files);
  `ios-swift-fixtures.yml` has Xcode build the apps of `swift/fixtures/`.

## Standalone network proxy (`dev.apksim.net.StandaloneProxy`)
Unlike `dev.apksim.net.Net` (static per-JVM state for Android instances), each `StandaloneProxy` owns isolated
`Conditions`, `Recording` (HAR record/replay), `DeviceCa` root CA (`ca.crt`), `TrafficCounters`, and sockets on
an ephemeral loopback HTTP/CONNECT port (with upstream HTTPS endpoint identification enabled and offline/refuse
checked before DNS/loopback checks). `Session` starts one per iOS session when network inspection, conditions,
or recording is active, passes `--ios-net-proxy 127.0.0.1:<PORT> --ios-ca-cert <ca.crt>` to the runner, and
routes `network ...` commands to it.

## XCTest and XCUITest

`apksim xctest` runs `scripts/ios-xctest.py` before JVM setup. It resolves an exact iOS Simulator UDID or
unique name from simctl and passes the discovered ID to Xcode. No app is repackaged. Only trusted
`.xctestrun` products belong here. `scripts/ios-xctest-check.py` covers routing, device ambiguity, test selection,
failure exit codes and JUnit output from the xcresulttool test tree. Reports declare UTF-8 even under an ASCII locale.
The exporter removes characters forbidden in XML 1.0 from failure messages and test names.
The Linux image omits the Mac script.

## Serve, Beam and Python tooling compatibility
- `Catalog`, `Serve`, `Session`, `Beam`, `BeamStore`, `DeviceHandoff`, `SlotPack`, `serve.html`, `compare.html`:
  catalog `.ipa`/`.app.zip`/`.app` alongside APKs with `"platform": "ios"`, `"iosTarget"`, `"encrypted"`,
  `"bundleId"`, `"serverSupported"`, and `"beamSupported"`. On Linux without `APKSIM_IOS_RUNNER`, `Serve`
  catalogs iOS builds and returns structured `beamRequired` guidance so the browser offers **"Run on this Mac"**
  via `apksim beam`. `SlotPack.packContainer` packs raw top-level `Documents/`, `Library/`, `tmp/` containers
  for `import-data` handoff before process launch, and `Beam.grantLock` serializes `importing → grants →
  seedsTaken` handoff state against `sweepBeam()`. `Session.check` allows iOS-safe commands (`home`, `lock`,
  `biometrics`, `appearance`, `locale`, `location`, `open`, `rotate`, `device`, `network`, etc.) while
  blocking host-path commands (`shot`, `export-data`, `import-data`).
- `scripts/ios_mock_runner.py`: stdlib-only Python mock runner implementing the full `ios-protocol.md`
  `--control` + binary `stream` wire protocol (standards-compliant baseline JFIF JPEG + RGB PNG encoders,
  optional synthetic Annex B H.264 + flag-2 PNG still mode via `APKSIM_IOS_MOCK_CODEC=h264`, HTTP/CSRF guard,
  `--control-token-file` auth, `netprobe` proxy verification, container `export-data`/`import-data` with
  zip-slip validation). `APKSIM_IOS_MOCK_NATIVE=1` makes it answer as the native runners do: `unknown command: X` for
  the verbs they lack (`config`, `clock`, which only the Linux runner has, `a11y`, `rec` and others), and a view controller's class for
  `activity`.
- `scripts/ios_archive.py`: the launcher's and `apksim compat`'s parser. A password, an unknown ZIP version or method,
  a bad stream, or an entry over its limit (4 MiB for a plist, 4 KiB for a symlink, 1 GiB for the executable) is one
  line on standard error and exit 2.
- `apksim` (the launcher): options that only the Android runtime has are named on standard error and left out;
  `--instrument` and `--network record|replay` are refused with exit 2, as nothing would run or be recorded.
- `scripts/mcp.py`: synced with Android's full 25-tool MCP surface (`state`, `checkpoint`, `checkpoints`, `restore`,
  `drop_checkpoint`, `steps`, and `parse_tree`), while keeping `SERVER_INFO = {"name": "apksim", ...}` unchanged.
  For iOS instances (`i.ios` or fallback on `unknown command:`), `nodes` and `selector` (`resId=` / `testTag=` /
  `text=` / `role=`) filter flat `nodes` output directly (preserving `id` and `role`, with UIButton label dedup),
  and `state` skips Android-only `ui rev` so `state(bounds=True, screenshot=True)` works on both platforms.
  `LAUNCH_OPTIONS` allows `--ios-backend`, `--ios-profile`, `--ios-keep`, `--ios-device`, and `--ios-udid`.
- `coresim` external simulators (`--ios-udid`, `--ios-device-set`): `sim_pool.m` separates `lock_dir` (per-user
  `apksim-ios-ext-locks` in the macOS user temporary directory for external UDIDs so checkouts with different `STATE` dirs do not collide;
  `<STATE>/ios/pool` for pooled simulators) from `pool_dir` (the CoreSimulator device set passed to `simctl --set`)
  so advisory locks (`run-<UDID>.lock`) and shim port files (`shim-<UDID>.port`) never pollute external device sets.
  Pooled launches also hold the per-user lock, so a second checkout cannot drive that UDID through an explicit device set.
  The per-user lock file carries the service state across checkouts. A pooled launch imports older local state
  when the shared file is empty and mirrors changes locally. Booting with preserved overrides clears both the
  readiness and diet-completed flags so a later diet launch checks the new boot.
  When `--ios-udid` is set without `--ios-device-set`, `pool_dir` defaults to `~/Library/Developer/CoreSimulator/Devices`.
  Without explicit `--ios-profile` or `--ios-keep`, `preserve_profile` boots and uses the simulator without writing
  `disabled.plist` or unloading daemons (preserving existing `simslim`-tuned simulators).
- `tap-id` and `sensor shake`: implemented in both `coresim` (`sim_shim.m` / `sim_a11y.m` / `sim_controls.m`, delivering
  `motionEnded:UIEventSubtypeMotionShake` once to the topmost controller with `notifyutil -p com.apple.UIKit.SimulatorShake`
  fallback when the shim is absent) and `uikitmac` (`shim_tree.m` / `shim_controls.m`) for cross-platform React Native
  `testID` tapping and Dev Menu shake triggers.
- `apksim both` (`scripts/launch-both.py`, tested by `scripts/launch-both-check.py`): launches one Android target and
  one iOS target concurrently with independent control ports (`[apksim] android control=PORT` / `[apksim] ios control=PORT`,
  or `--json`), routes shared, Android-only, and `--ios-*` options, supports `--metro [HOST:]PORT` (mapping Android's
  `10.0.2.2` to host loopback), tears down the sibling on partial startup failure, and stops both cleanly on
  `SIGINT`/`SIGTERM`.
- `scripts/ctl.py`, `scripts/mcp.py`, `scripts/crawl.py`: lightweight updates to read `launch.info` iOS fields
  (`platform`, `backend`, `bundleId`), accept `.app` directory bundles alongside files, fall back to `display`
  when `config` lacks `mBounds`, allow `--ios-backend`/`--ios-profile`/`--ios-keep`/`--ios-device`/`--ios-udid` and
  `biometrics` in MCP, and skip Android-only `--jvm`/`android_id` flags when crawling iOS bundles.

## What was checked (Linux + Apple Silicon macOS 26.1)
- **Checked on Apple Silicon macOS 26.1 / Xcode 26.1 (iOS 26.1 runtime, SIP enabled):**
  - All four native targets (`apksim-ios-coresim`, `apksim-ios-uikitmac`, `libapksim_ios_shim.dylib` with
    `-target arm64-apple-ios15.0-macabi`, and `libapksim_ios_sim_shim.dylib` with
    `-target arm64-apple-ios15.0-simulator`) compiled cleanly with `-Wall -Wextra -Werror`.
  - `native/ios/common/ios_protocol_test.c` passed natively on macOS arm64.
  - `python3 scripts/ios-macos-e2e-check.py --strict-uikitmac` and `python3 scripts/ios-realworld-e2e-check.py`
    (SwiftUI + embedded dynamic `SmokeKit.framework` + `URLSession` + `--ios-net-proxy` + `export-data` JSON)
    both passed back-to-back on real compiled apps:
    - **`coresim` (diet, iPhone 17 / iOS 26.1):** **direct zero-copy `IOSurface` capture attached** (no
      `simctl io screenshot` fallback); 43/43 non-essential background daemons booted out (`com.apple.geod`
      preserved so `MKMapView` vector tiles render live); **in-process `libapksim_ios_sim_shim.dylib` loaded
      under SIP**, enabling full live SwiftUI/UIKit `viewtree`/`nodes`/`tap-text Increment` and 100%
      `--ios-net-proxy` interception (`proxy hits: +1` even on loopback `127.0.0.1`); cold first boot +
      install 32.2–61.3 s; **warm pooled launch 1.22–3.20 s**; `tap` via `IndigoHIDMessageForMouseNSEvent`
      (`0x32`), `appearance dark`, `biometrics`, `location`, `clipboard`, `export-data` + `import-data`, JPEG
      stream **5.1–8.0 ms** (89 KB), VideoToolbox H.264 keyframe (64 ms, 4.5 KB Annex B).
    - **`uikitmac` (single-process `.ipa`, SIP enabled):** `DeviceSmoke.ipa` cold launch **0.63–2.47 s**
      (11–24 MB `footprintMb`), `RealWorldSwiftUI.ipa` (SwiftUI + dynamic `SmokeKit.framework`) cold launch
      **0.75–1.61 s** (**28–30 MB `footprintMb`**); `display: 786x1704 @2x` settled on very first query;
      100% of `URLSession` traffic routed through `--ios-net-proxy` (`proxy hits: +1`); JPEG stream 2.3–2.9 ms
      (31 KB); VideoToolbox H.264 keyframe 24.3–25.4 ms (2.1 KB Annex B); live UIKit + SwiftUI + Compose
      Multiplatform/Skiko/Metal + `AVPlayerLayer` + `WKWebView` + `JavaScriptCore` capture, touch, and text
      input; verified across multi-service test apps (MapKit, CoreLocation, CoreBluetooth,
      LocalAuthentication, UserNotifications, Push/APNs, `UIImagePickerController` + `PHPickerViewController`,
      live `AVCaptureSession` `CMSampleBuffer` streaming + preview, CoreMotion/Pedometer, HealthKit,
      AVAudioSession, WebSocket, Deep Links, Keychain persistence across `export-data`/`import-data`, and live
      `apksim serve` Chrome streaming at 30 fps H.264).
  - Remaining macOS 26.1 / Xcode 26.1 caveats:
    - **CoreSimulator `UNUserNotificationCenter` prompt & BLE:** Apple's `simctl privacy` does not pre-grant
      `UserNotifications` (first-run alert still requires a `tap`) and Apple's Simulator has no Bluetooth radio
      (`CBCentralManager` reports `.unsupported`; simulated BLE is available on `uikitmac`).
    - **Live Chrome `apksim serve` (Linux) → `apksim beam` (macOS):** verified end-to-end on Linux with mock
      runner + headless Chrome; physical MacBook Chrome Beam smoke check still optional.
- **Checked on Linux (x86_64 devbox, OpenJDK 25):**
  - `scripts/ios-native-syntax-check.py`: all 20 `native/ios/` files / 25 macOS, Mac Catalyst and simulator units (each
    with its target's own `-D` flags) pass `clang -fobjc-arc -Wall -Wextra -Werror` against mock Apple SDK headers + 1:1 C
    prototype & framework audit, a list of functions a target calls and does not define, and a comparison of the sources
    that `ios-macos-e2e-check.py` compiles with those of `build-native.sh`.
  - `native/ios/common/ios_protocol_test.c`: 8/8 pass under `clang -O2 -Werror` and `gcc -fsanitize=address,undefined`.
  - `scripts/ios-encoder-linux-check.py`: decodes what `ios_encoder_linux.c` encodes and runs `ios_protocol.c` over it,
    under the address and undefined sanitizers.
  - `scripts/ios-shim-logic-check.py`: `shim_input.m` and `shim_tree.m` run against `scripts/ios-shim-logic/` (the UIKit
    they use, small, on GNUstep Base), their replies read with `crawl.py`'s and `mcp.py`'s parsers; from
    `shim_capture.m` the frame hash and the wide pixel formats. Capture and the private touch SPI need a Mac.
  - `scripts/ios-archive-check.py`: `ios_archive.m` without its `Info.plist` reader, with the real `unzip` and `zip`:
    archives that `unzip` would extract differently from what the validator read, container import and export that
    cannot finish, deep folders on a 512 KB stack, the choice among several apps and fat headers against
    `ios_archive.py`, and 8000 mutated files under AddressSanitizer and UBSan.
  - `scripts/ios-shim-exit-check.py`: the exit status and line of `--timeout`, `quit` and the app's own `exit()`, with
    the functions of `shim_init.m` that decide it and the real control server; and, with those of `shim_controls.m`,
    that what an app prints to stderr before it aborts, traps or quits comes out.
  - `scripts/ios-compat-check.py`, `scripts/ios-e2e-check.py`, `scripts/ios-full-e2e-check.py` (62/62: live
    `serve --allow-beam` + `beam` agent, 10/10 container handoff stress iterations, `StandaloneProxy` HTTP/HTTPS
    MITM + offline 503 + HAR record & offline replay, live `mcp.py` JSON-RPC stdio, `crawl.py`/`ctl.py`/`drive.py`).
  - `scripts/ios-browser-e2e-check.py` (64/64 in headless Google Chrome via Playwright: live iOS canvas frames,
    iOS controls, View-only Share sync, upload, Linux→Beam card, Encrypted IPA card, Android regression, and
    side-by-side `compare.html` divergence — 0 console/page errors).
  - `IosArchiveCheck` (11/11), `ServeIosCheck` (5/5), `scripts/check-launch-options.py`,
    `scripts/docs-site.py --no-build --strict`, and 65/65 runnable checks in `scripts/run-quick-checks.py`. All of
    these but the browser check and `docs-site.py` run in CI's `quick-checks` job, from `CHECKS` in that script.
    `ios-e2e-check.py` leaves out what needs `work/apksim.jar` when it is not built, and says so in its last line;
    `--require-serve` (what CI passes) makes that a failure.
- **Tightened since, and not yet run on a Mac:** `ios-macos-e2e-check.py` and `ios-realworld-e2e-check.py` now fail on
  an `error: ...` reply, require the app's counter to go up for `tap-text` and for a `tap` at the button's pixels,
  require the saved count and the proxy hit on both backends, and read a runner's output for as long as it runs.
  Without `--strict-uikitmac` only an app that macOS kills at its start (status 137), or that runs and never brings up
  its control port, is tolerated, and the last line then says `uikitmac NOT CHECKED`. This logic was driven on Linux against the mock runner only. Some controls of the
  runners were written from Apple's documentation alone and need a look there: on `coresim` the time zone (an app that
  prints `TimeZone.current`), `unlock` after `lock`, `animscale 0`, `settle` on the screenshot fallback and a closed
  terminal; on `uikitmac` `open` with SwiftUI's `onOpenURL`, `home` and `resume` with `scenePhase`, `--locale fr-FR`
  with a formatted date, and the message of a `fatalError`.
