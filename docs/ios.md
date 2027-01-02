# Running iOS apps with apksim

`apksim` runs unmodified iOS app bundles (`.app`, `.app.zip`, and `.ipa`) on macOS through the same launcher,
`--control` channel, `apksim serve` browser sessions, `apksim beam` local Mac handoff, network proxy/replay,
and `apksim mcp` workflows used for Android APKs.

```bash
apksim MyApp.app.zip
apksim MyApp.ipa
apksim compat MyApp.ipa
```

iOS apps run on macOS. On Linux, `apksim compat` inspects iOS bundles, `apksim serve` can catalog and upload iOS
builds so macOS visitors run them locally via `apksim beam`, and an experimental runner executes
unencrypted `arm64` device and simulator builds, in Objective-C or Swift, with UIKit or SwiftUI ([below](#ios-apps-on-linux-experimental)).

## Two macOS backends

By default (`--ios-backend auto`), `apksim` inspects `Info.plist` and the main Mach-O executable and picks the
backend that matches the binary:

| Bundle / Mach-O target | Backend | How it runs | Footprint & startup |
|---|---|---|---|
| `iphonesimulator` `.app`, `.app.zip`, or `.ipa` | `coresim` | **Diet Headless CoreSimulator** (`apksim-ios-coresim`): reuses a warm headless simulator under `<state>/ios/pool` without opening `Simulator.app`, and boots it without about 120 background services that an app under test does not need (`--ios-profile diet`). | On GitHub’s macOS runners, a new simulator used 1,309 MiB with a median pooled launch of 3.8 s. |
| Unencrypted `arm64` `iphoneos` `.ipa` (Apple Silicon Mac) | `uikitmac` | **Single-process UIKitForMac** (`apksim-ios-uikitmac` + `libapksim_ios_shim.dylib`): wraps the `.app` in a macOS `Wrapper/` bundle, rewrites `PLATFORM_IOS` slices to `PLATFORM_MACCATALYST` inside the wrapped copy, sanitizes restricted entitlements, ad-hoc re-signs, and launches as one native macOS process with SIP enabled (no `launchd_sim` or `SpringBoard`). | ~11–16 MB smoke footprint (~60–200 MB typical app), ~0.6 s cold start. |
| FairPlay-encrypted App Store `.ipa` (`cryptid != 0`) | `unsupported` | Refused with a diagnostic before launch. | — |

Override automatic selection with `--ios-backend coresim` or `--ios-backend uikitmac`.

### Diet Headless CoreSimulator (`--ios-backend coresim`)

Requires Xcode and an installed iOS Simulator runtime (`xcrun simctl`).

- **Headless warm pool:** `apksim-ios-coresim` manages its own headless CoreSimulator device set under
  `<state>/ios/pool` and never launches `Simulator.app`. Passing `--fresh` clears the app's data container
  without erasing the warm simulator.
- **Diet profile (`--ios-profile diet`, default):** the simulator boots without about 120 background services (Siri, Apple
  Intelligence, Spotlight's index, photo analysis, iCloud, Mail, widgets, Watch, News, ...). The wallpaper service stays on so switching to dark
  appearance keeps the app on screen. A simulator with an earlier diet's wallpaper override restarts once to restore it.

  The table shows medians of 6 or 7 starts per configuration on GitHub's macOS runners (3 CPUs, iOS 26.2).
  These measurements exclude the one-time restart for older simulators.

  | | `--ios-profile full` | earlier diet | diet |
  |---|---|---|---|
  | memory of the whole simulator, new | 3,981 MiB, 260 processes | 3,884 MiB, 251 | **1,309 MiB, 86** |
  | memory after a later boot | 3,255 MiB, 230 processes | 2,634 MiB, 184 | **1,299 MiB, 85** |
  | from the first boot to the running app | 199 s | 238 s | **82 s** |
  | from a later boot to the running app | 105 s | 112 s | **45 s** |

  An app that keeps photos, contacts, calendar, HealthKit and music on has 1.9 GB where the full profile has 4.0 GB (one start each).

- **What stays on:** push, notifications, location and maps, the keychain, web views, universal links, sharing, accessibility,
  background downloads and StoreKit requests are never off. Photos, contacts, calendar, HealthKit, HomeKit, the music library and speech
  recognition stay on by themselves for an app whose `Info.plist` has the usage text for them (`NSPhotoLibraryUsageDescription`, ...),
  and photos, contacts, calendar and Watch for one that links PhotosUI, ContactsUI, EventKitUI or WatchConnectivity.
- **`--ios-keep LIST`** keeps more: `widgets`, `siri`, `speech`, `spotlight`, `photos`, `contacts`, `calendar`, `mail`,
  `health`, `home`, `store`, `music`, `wallet`, `icloud`, `messages` (calls too), `family`, `safari`, `watch`, `news`, `devices`, `system`, or
  `all`. A simulator that runs without one of them restarts once for it and keeps it from then on. `permission grant photos` says so when
  the service behind a permission is off. Without `spotlight` an app's `CSSearchableIndex`
  calls fail, and the files picker shows an error instead of the recent files.
- **`--ios-profile full`** is Apple's untouched simulator, also in one that ran with the diet before: it restarts with every service.
- **Capture, input & accessibility:** Attaches to the simulator framebuffer via `IOSurface` (with an automatic
  fallback to `simctl io screenshot`), injects touch/keyboard events via `IndigoHID`, and queries the
  accessibility tree via `AXPTranslator`.

### Single-process UIKitForMac (`--ios-backend uikitmac`)

Requires an **Apple Silicon (`arm64`) Mac** and an **unencrypted** `arm64` `PLATFORM_IOS` build (such as an
internal development, ad-hoc, or CI archive built without FairPlay encryption). Works with macOS SIP enabled.

- **Wrapper, Mach-O rewrite & signing:** `apksim-ios-uikitmac` unpacks the `.ipa` into the app's cache slot,
  builds the macOS `Wrapper/<Name>.app` (`WrappedBundle` symlink) layout, rewrites `LC_BUILD_VERSION`
  `PLATFORM_IOS` slices to `PLATFORM_MACCATALYST` across the wrapped copy (with `/usr/bin/vtool` fallback for
  legacy binaries) so AMFI allows ad-hoc execution under SIP, strips restricted entitlements that cannot be
  ad-hoc signed (such as `aps-environment`, associated domains, iCloud, and foreign keychain access groups),
  adds `get-task-allow` and `disable-library-validation`, and ad-hoc re-signs embedded frameworks, plugins,
  and the bundle bottom-up with `/usr/bin/codesign`.
- **In-process shim:** Launches the wrapped binary directly with `DYLD_INSERT_LIBRARIES` pointing to
  `libapksim_ios_shim.dylib` (gated by `APKSIM_IOS_SHIM=1`). The shim installs `NSURLSessionConfiguration`
  proxy/CA swizzles, `CAMetalLayer`/`MTLCommandBuffer` and `AVPlayerLayer` GPU capture (for Metal,
  Skiko/Compose Multiplatform, `MKMapView`, and H.264/HLS video playback), per-slot Keychain interposition,
  and pure-runtime service hooks (`CoreLocation`, `LocalAuthentication`, `CoreBluetooth`,
  `UserNotifications`/Push, `AVCaptureSession` + `UIImagePickerController` + `PHPickerViewController`,
  `CoreMotion`/`CMPedometer`, and `HealthKit`) before `main()`, defers binding the `--control` TCP channel
  until scene/app launch (so macOS RunningBoard does not defunct the socket), serves VideoToolbox H.264 / JPEG
  / settled PNG `stream`, synthesizes `UITouch`/`UIKeyInput` events, walks `UIWindow`/`UIView`/`UIAccessibility`
  directly on the main thread, and reports real `task_vm_info` physical footprint in `stats`.

## Pre-flight check (`apksim compat`)

Inspect any `.ipa`, `.app`, or `.app.zip` on macOS or Linux without launching it:

```bash
apksim compat MyApp.ipa
apksim compat --json MyApp.app.zip
```

`apksim compat` parses `Info.plist` (XML and Apple binary `bplist00`) and thin or universal FAT/FAT64 Mach-O
headers to report bundle ID, version, minimum iOS version, architectures, simulator vs. device platform,
FairPlay encryption (`cryptid`), and the recommended backend (`coresim`, `uikitmac`, or `unsupported` with the
exact reason).

## Launch options

| Option | Values | Default | Notes |
|---|---|---|---|
| `--ios-backend` | `auto\|coresim\|uikitmac` | `auto` | Choose CoreSimulator or Apple Silicon UIKitForMac |
| `--ios-profile` | `diet\|full` | `diet` | `diet` boots the simulator without the background services an app does not need, `full` is Apple's untouched simulator |
| `--ios-keep` | `LIST` | *(unset)* | Groups of services that stay on in the diet profile, such as `photos,store`, or `all` |
| `--ios-device` | `NAME` | `iPhone 16` | Simulator device type or window preset (e.g. `"iPhone 16 Pro"`, `"iPad Air"`) |
| `--ios-udid` | `UDID` | *(unset)* | Reuse an existing CoreSimulator device by UDID (preserves its daemon overrides unless `--ios-profile` or `--ios-keep` is passed) |
| `--ios-device-set` | `DIR` | `<STATE>/ios/pool` | CoreSimulator device set directory (defaults to Xcode's default set when `--ios-udid` is set without `--ios-device-set`) |
| `--ios-net-proxy` | `HOST:PORT` | *(unset)* | Loopback HTTP/CONNECT proxy from `dev.apksim.net.StandaloneProxy` |
| `--ios-ca-cert` | `PATH` | *(unset)* | PEM root CA certificate trusted for HTTPS interception |
| `--plugin` | `ID\|DIR` | *(none)* | A [plugin of the Linux runner](#ios-apps-on-linux-experimental); repeatable, only on the local command line |

Common `apksim` flags — `--headless`, `--fresh`, `--control auto|PORT`, `--control-token-file`, `--device`,
`--appearance`, `--locale`, `--timezone`, `--location`, `--max-fps`, `--permissions`, `--biometrics`,
`--no-network`, `--timeout`, `--shot`, and `--exit-after-first-frame` — work alongside the iOS flags, and `--clock` and `--audio` with the Linux runner.
Other launch options belong to the Android runtime: the launcher names the ones it left out on standard error, and
refuses `--instrument` and `--network record|replay`.

## Paired Android + iOS launch (`apksim both`)

Launch an Android APK and an iOS bundle together with independent control ports:

```bash
apksim both --headless MyApp.apk MyApp.ipa
apksim both --metro 8081 --ios-udid <UDID> MyApp.apk MyApp.app
```

Shared flags (`--headless`, `--fresh`, `--appearance`, `--locale`, `--timezone`, `--location`, `--timeout`,
`--no-network`, `--exit-after-first-frame`) apply to both instances; `--ios-*` flags go only to iOS, and Android
flags go only to Android. `--metro [HOST:]PORT` maps Android's `10.0.2.2` alias to host loopback (preserving ports for
the default `127.0.0.1` / `8081` so other dev APIs on `10.0.2.2` keep working; iOS Simulator and Catalyst reach host
`127.0.0.1` directly, so a custom port override only remaps Android). Both instances announce their independent control
ports (`[apksim] android control=PORT` and `[apksim] ios control=PORT`, or `--json`), tear down cleanly together on
`SIGINT`/`SIGTERM`, and stop the sibling if either fails to start.

## Browser previews (`apksim serve`) and Beam (`apksim beam`)

`apksim serve` accepts `.ipa`, `.app.zip`, and `.app` bundles in `--apps` folders and via uploads alongside
Android APKs:

```bash
apksim serve --apps ./builds --allow-beam
```

- **Platform-aware UI:** When a tab opens an iOS app, the browser UI adapts automatically — hiding Android-only
  controls (`adb shell`, 3-button Android navigation bar) and showing iOS controls (Home, Face ID / Touch ID
  match/nomatch, Dark/Light appearance, Rotate, Deep Link, Locale, Location, Network conditions, Share, and
  Compare).
- **Linux server → Mac Beam flow:** A Linux `apksim serve` host (such as a CI preview server or Cloud Run) without the
  [Linux runner](#ios-apps-on-linux-experimental) can
  still catalog, upload, and share iOS builds. Its API marks iOS entries with `"serverSupported": false` and
  `"beamSupported": true`, and the browser guides Mac visitors to launch the build locally with `apksim beam`
  (**"Run on this Mac"**).
- **No sandbox for a beamed iOS app:** a beamed APK runs in the beam sandbox (docs/beam.md); an iOS build runs as an
  ordinary Mac process with the access of whoever started the agent, and the consent prompt says so. "Always Allow" for
  a site covers its iOS builds too: choose it only for a site whose builds you would open on this Mac anyway.
- **Data container handoff:** Moving a session with its data uses `export-data` and `import-data` over the
  control channel to pack and unpack the app's `Documents/`, `Library/` (excluding transient caches), and
  `tmp/` directories safely.

## Network proxy and replay

Out-of-process iOS runners reuse apksim's network engine through `dev.apksim.net.StandaloneProxy` (an isolated
per-session loopback HTTP/CONNECT proxy supporting HAR recording and offline replay, `DeviceCa` HTTPS MITM,
and latency/bandwidth/loss/offline conditions):

- In `coresim` mode, passing `--ios-net-proxy` and `--ios-ca-cert` installs the session CA certificate with
  `simctl keychain add-root-cert` and routes simulator HTTP(S) traffic to the proxy.
- In `uikitmac` mode, `libapksim_ios_shim.dylib` swizzles `NSURLSessionConfiguration` to point
  `connectionProxyDictionary` at the proxy and anchors the session CA certificate during TLS trust evaluation.
- The Linux runner checks servers against the system's certificate authorities and the one from `--ios-ca-cert`. A server
  that fails gets in only as on iOS: the app's delegate answers the challenge with a credential for its trust, and App
  Transport Security has an exception for the host (addresses, `.local` and names without a dot need none).
- In a session of `apksim serve` or `apksim beam`, `network 3g|lossy|latency MS|bandwidth KBPS|failures` change the
  conditions live. A runner by itself knows `network status|online|offline|proxy HOST:PORT|proxy off` and answers an
  error to the others.

## Automation, MCP and Linux CI testing

Every iOS runner speaks the same `--control` TCP protocol and binary `stream` wire format as the Android
runtime. Each backend supports a different set of commands.

- **`scripts/drive.py PORT CMD...`** and **`scripts/ctl.py list` / `@BUNDLE_ID CMD`** drive running iOS
  instances (`tap`, `swipe`, `drag`, `pinch`, `type`, `key`, `home`, `lock`, `appearance`, `locale`, `timezone`,
  `location`, `open`, `permission`, `biometrics`, `clipboard`, `rotate`, `device`, `viewtree`, `nodes`, `tap-text`,
  `logcat`, `network`, `shot`, `settle`, `restart`, `stats`, `ping`, `quit`). On macOS (`coresim` and `uikitmac`),
  `tap-id` (exact match on `accessibilityIdentifier` / React Native `testID`) and `sensor shake` are also supported.
  `uikitmac` alone also has `bluetooth`
  (`ble`), `push`, `pick`, `camera`, `sensor` and `health`, and the Linux runner `gaps`, `clock` and what plays other devices: `bluetooth`, `gamepad`, `watch`, `nfc`, `call` and `gamecenter`. A runner answers
  `unknown command: X` to what it does not have, and `error: ...` to what it cannot do: `rotate landscape` and
  `biometrics cancel` on `coresim`, `restart` on `uikitmac` (quit the app and launch it again). On `coresim` taps miss in
  an app without a launch screen (no `UILaunchScreen`, `UILaunchStoryboardName` or `UILaunchImages` in its `Info.plist`), which iOS may show scaled up from 320x480: a
  warning says so at launch.
- **`apksim mcp --apps DIR`** launches `.ipa`, `.app.zip`, and unpacked `.app` bundles, passes safe
  `--ios-backend` / `--ios-profile` / `--ios-device` options, and drives `tap`, `type`, `swipe`, `nodes`,
  `screenshot`, and `device` controls including `biometrics`.
- **Linux CI mock runner (`APKSIM_IOS_RUNNER`):** Setting `APKSIM_IOS_RUNNER=scripts/ios_mock_runner.py` lets
  Linux CI and local tests exercise the full `apksim` launcher, control channel, binary `stream` frames,
  `drive.py`, `ctl.py`, `mcp.py`, and `apksim serve` stack against synthetic `.ipa` / `.app.zip` / `.app`
  fixtures (`scripts/ios-e2e-check.py` and `scripts/ios-compat-check.py`).

## XCTest and XCUITest on macOS

Use Xcode's `build-for-testing` for an iOS Simulator destination first. Keep the resulting
`.xctestrun` file with its test bundles, host apps and UI test runners in the build products folder.
Only run trusted products. Xcode executes their code with your user account.

```bash
apksim xctest --list-devices
apksim xctest Build/Products/Tests.xctestrun --device "iPhone 16" \
  --only AppTests --skip AppTests/SlowTests \
  --result-bundle Run.xcresult --junit results.xml
```

Choose an available simulator by UDID if more than one has that name. Repeat `--only` and `--skip`
for additional Xcode test identifiers. Both filters are optional. The runner uses `test-without-building`
on one simulator, without parallel clones. Xcode manages that device and can change its installed apps or data.
It does not use the launcher's private CoreSimulator pool.

Choose new paths for the optional result bundle and XML file. JUnit export requires the bundle and Xcode 16
or later. It reports one result per test case, including the outcome of retries. Test failures preserve
Xcode's exit status even if report export also fails. A requested report with no cases fails the command.

## iOS apps on Linux (experimental)

`experimental/ios-linux-macho` runs an unencrypted `arm64` `.ipa` in an ordinary Linux container, without a Mac, a
virtual machine or anything of Apple's: it loads the app's own machine code and gives it an Objective-C runtime,
Foundation, UIKit, SwiftUI and smaller frameworks written for apksim, and Swift's own libraries. On an x86_64 machine the
image runs under QEMU, several times slower. The examples below use the same launcher and control channel as Android.

```bash
docker buildx build --platform linux/arm64 --load -t apksim-ios-linux -f experimental/ios-linux-macho/Dockerfile .
docker run --rm -p 127.0.0.1:7600:7600 -v "$PWD:/w" apksim-ios-linux --control 7600 --control-bind 0.0.0.0 /w/MyApp.ipa

# Or in place of the Mac runners, on an arm64 Linux machine that has the image's /opt/apksim-ios-linux:
export APKSIM_IOS_RUNNER=/opt/apksim-ios-linux/apksim-ios-linux
apksim MyApp.ipa            # also crawl.py, mcp.py, ctl.py, drive.py
apksim serve --apps ./builds
```

### Headless testing on Linux

With `APKSIM_IOS_RUNNER` set as above, run these from a checkout on the machine with the runner.

```bash
python3 scripts/bench.py 5 MyApp.ipa --mem
python3 scripts/fleet.py 2 MyApp.ipa -- 'settle' 'nodes' 'stats'
python3 scripts/crawl.py MyApp.ipa --out work/crawl --max-screens 12
python3 scripts/snapshot.py screens.json --update
python3 scripts/snapshot.py screens.json -j 2
```

The benchmark reports cold starts from runner startup to first frame and samples resident memory five seconds later with `--mem`.
There is no standby on iOS. Fleet runs the same commands on each instance. Use separate data slots when tests need persistent state.

For screenshot comparisons, place `screens.json` beside the IPA. This example captures four combinations.

```json
{
  "ipa": "MyApp.ipa",
  "goldens": "goldens",
  "matrix": {"device": ["phone", "tablet"], "appearance": ["light", "dark"]},
  "screens": [{"name": "home"}]
}
```

Use `--ipa PATH` to test another build. Review the reference images before keeping them. A mismatch exits with status 1 and
produces an HTML report and pixel differences. The [snapshot guide](snapshots.md) describes steps and tolerances.
The Linux runner maps `fontscale` to the nearest Dynamic Type size. With `"clock": "2026-01-01T09:41:00Z"` in the
spec it stops the date that the app sees at that instant, so a screen with a date or a running clock is the same in every run.
Keep goldens separate for different rendering backends. The macOS runners lack the Linux runner's `diff` command.

### The date an app sees

On the Linux runner, `--clock` and the command `clock` choose it. The words are those of apksim for Android, with a few more:

```bash
apksim --clock "freeze 2026-01-01T09:41:00Z" MyApp.ipa   # stands still; without `freeze` it runs on from there
scripts/ctl.py @com.example.app "clock advance 1h30m"      # and what was due in that time comes at once
scripts/ctl.py @com.example.app "clock run"                # `clock` tells the date, `clock real` goes back to the machine's
```

Only the wall clock moves. Animations, network calls, timeouts and `settle` count on the uptime, which never stops, so a frozen date
hangs none of them. Timers and local notifications that are due when you move the clock fire. `restart` keeps the setting.
[The runner's README](../experimental/ios-linux-macho/README.md#use) has the details and the limits. The Mac's runners have no `clock`.

### UI tests (XCUITest) on Linux

The Linux runner runs a UI test bundle that Xcode built for the simulator (`arm64`), as it is, against the app that was built with it:

```bash
xcodebuild build-for-testing -scheme MyApp -destination 'generic/platform=iOS Simulator'     # on a Mac, once
apksim-ios-linux --xcuitest MyAppUITests-Runner.app --only LoginTests --junit results.xml --attachments pictures MyApp.app
```

- The tests are the `NAME-Runner.app` folder that Xcode makes, the `NAME.xctest` in it, or a `.zip` of either. Only the test bundle is used:
  Apple's program and frameworks around it are not loaded and need not be copied.
- `--only` and `--skip` take `Class` or `Class/test`, several with commas. A successful run needs at least one passing test and no failures. Empty selections and runs where every test skipped exit with status 1.
- A run that crashes or reaches `--timeout` still writes the `--junit` report, with the test that it ended in as an error. One that is killed (SIGKILL) leaves no report, but `results.xml.part`.
- `--attachments DIR` keeps what the tests attach, by test, and `failure.png`, the screen at the end of a test that failed.
- The app runs as a process of its own, as on a phone, and each `launch()` starts a new one. Each app keeps its own data across launches. `--fresh` empties
  it first. Options such as `--device`, `--locale`, `--permissions` or `--no-network` are the app's.
  Each launch applies `--clock` to the app. The test bundle keeps real time, so its waits still expire.
- Add `--xcui-app Helper.app` for each companion app the test runs. Use `XCUIApplication(bundleIdentifier:)` to select one.
  Call `terminate()` before switching apps within a test. Only one app runs at a time. The runner closes a companion
  left open before the next test begins. A query made for the first app cannot act on a control in the second.
- Nothing but the tests reaches the app while they run. `--control auto` opens a control port for each launch too, to look at it from outside.

What works:

| | |
|---|---|
| `XCUIApplication` | `launch`, `terminate`, `activate`, `open(_:)`, `state`, `wait(for:timeout:)`, `launchArguments`, `launchEnvironment`; `init(bundleIdentifier:)` for the primary app, registered companions and `com.apple.springboard`, which has the system's alerts and nothing else; `resetAuthorizationStatus(for:)` |
| `XCUIElementQuery` | the query of every type, `descendants`, `children`, `matching` and `containing` by predicate, type and identifier, subscripts, `count`, `element`, `element(boundBy:)`, `element(matching:)`, `firstMatch`, `allElementsBoundByIndex`, `allElementsBoundByAccessibilityElement`, `debugDescription` |
| `XCUIElement` | `exists`, `waitForExistence`, `waitForNonExistence`, `isHittable`, `isEnabled`, `isSelected`, `label`, `value`, `identifier`, `placeholderValue`, `title`, `frame`, `elementType`, `snapshot()`, `normalizedSliderPosition` |
| Events | `tap`, `doubleTap`, `twoFingerTap`, `tap(withNumberOfTaps:numberOfTouches:)`, `press(forDuration:)` with and without a drag, the four swipes with their velocities, `pinch`, `rotate`, `typeText`, `typeKey` for letters, digits and the editing keys, `adjust(toNormalizedSliderPosition:)`, `adjust(toPickerWheelValue:)`. An element that is scrolled away is scrolled to first |
| `XCUICoordinate` | offsets, `screenPoint`, `tap`, `doubleTap`, `press(forDuration:)` with and without a drag |
| `XCUIDevice` | `hasHardwareButton`, `press(.home)`, `orientation`, `appearance` and `location`. Set a location before launch or during a test. Clearing it restores the command-line location. The app still needs permission. |
| Keyboard | Tap English letters, Shift, Space, Delete and Return. The keys appear in queries while an editor has focus. Text views exposed as separate accessibility elements can report keyboard focus when they share an input view. |
| Accessibility | `performAccessibilityAudit` for `.hitRegion` and `.sufficientElementDescription`, including an issue handler. The checks use visible frames and accessible descriptions, so findings can differ from Apple's. |
| Pictures | `screenshot()` of the screen, the app and an element, `XCTAttachment` |
| Alerts in the way | `addUIInterruptionMonitor`, for an alert of the system and for one of the app over the element that is touched. An alert that no monitor handles is answered as Apple's does: Cancel, or else what it asks for |
| XCTest | Swift and Objective-C, `async` tests and `setUp`, predicate expectations, `XCTContext.runActivity`, teardown blocks |

What does not:

- The keyboard is absent from screenshots. Alternate layouts, caps lock and long presses on keys are unsupported.
- Asking for other audits, including `.all`, fails the test. Select just the checks you want.
- **Not implemented** are `siriService` and `system`, pressing the volume, action or camera buttons, `perform(withKeyModifiers:block:)`, pointer events (`hover`,
  `click`, `scroll(byDeltaX:deltaY:)`), simultaneous apps, `XCTExpectFailure`, `XCTIssue` made in Swift, metrics (`measure(metrics:)`), and an override of
  `record(_:)`, which is not called.
- **Sooner than there:** a predicate expectation looks at once and ten times a second. Apple's looks once a second, the first time after one, so a timeout below that always fails there.
- **Scroll bars and the words of symbols:** Apple's tree has an element for each scroll bar, and spoken names for SF Symbols ("Favorite" for `star`). Here a scroll view
  has none, and a symbol without a label of the app's own has its name as `identifier` and an empty `label`.
- **The same place and size** are not to be expected: rows, bars and alerts are a few points higher or lower than iOS 26 draws them, so a test with fixed coordinates may miss.
- **Web pages and maps** are one element, without what is in them. Rows beyond the first 1000 of a table that are not on the screen are left out, and the log says so.
- Widgets, Live Activities and extensions are not there, as the runner has none.

**What is missing fails.** A test that uses one of these fails and names it, also when the test itself goes on, and so does a test whose app ended by itself (Apple's
simulator let one pass whose app crashed where no assertion looked). What the runner
finds follows Apple's simulator (iOS 26): a fixture in the repository runs on both, and every test has to end the same way. Where Apple documents nothing and the fixture does not look, the code says
UNDOCUMENTED. The [design](../experimental/ios-linux-macho/frameworks/System/XCTest/DESIGN.md) says more.

### What the Linux runner supports

- **Swift:** the language's own libraries (`libswiftCore`, concurrency, regular expressions and so on) are there, compiled from
  the open-source release that Apple's come from, and so are Foundation, Combine and Swift's side of UIKit, Dispatch, os and others.
  An app that needs a Swift library or framework which is not there starts, and ends with exit 134 and the name of the first
  thing of it that it uses.
- **SwiftUI** is implemented from public documentation. The [design notes](../experimental/ios-linux-macho/swift/SwiftUI/DESIGN.md#8-how-far-it-is)
  describe tested apps, layout differences and remaining gaps. Text uses Inter and fallback fonts.
- **Plugins** add OpenGL ES (`opengl`), video and audio decoders (`video`), and full web pages (`web`). Each plugin runs trusted local code.
  See [PLUGINS.md](../experimental/ios-linux-macho/PLUGINS.md) for installation. With an ALSA device available, use
  `--plugin video --audio on` for AVPlayer file playback. Audio output defaults to off.
- **Limits** include encrypted App Store builds, simulator builds without `arm64` code, and apps built with the C++ library of iOS 6.
  Metal uses software rendering and supports a subset of shaders. Maps can draw the app's own tiles. Widgets, Live Activities and Siri
  do not run. Check `gaps` or look for `[apksim] gap:` in the log to diagnose missing APIs.

Its [README](../experimental/ios-linux-macho/README.md) has the options, exit statuses and design.

## Limitations

- **macOS for most apps:** neither CoreSimulator nor UIKitForMac runs on Linux, and the Linux runner above is
  an experiment that lacks what is named there. Linux hosts can also run `apksim compat`, host iOS builds in `apksim serve` for Mac `apksim beam`
  clients, and run protocol tests against `scripts/ios_mock_runner.py`.
- **No FairPlay-encrypted App Store `.ipa` files:** Binaries with `LC_ENCRYPTION_INFO(_64)` `cryptid != 0`
  cannot be decrypted or re-signed and are rejected by `apksim compat` and every runner.
- **UIKitForMac scope:** Requires Apple Silicon (`arm64`) macOS and an unencrypted `arm64` `iphoneos` binary.
  Apps relying on restricted Apple entitlements (push notifications, iCloud/CloudKit, App Groups tied to a
  provisioning profile, or hardware-only frameworks such as ARKit/CarPlay) may fail or degrade after
  entitlement sanitization; use `--ios-backend coresim` with a simulator build for fuller iOS framework
  behavior.
- **XCTest and XCUITest** through `apksim xctest` require macOS, Xcode and simulator test products. On Linux the runner takes UI test bundles itself
  ([above](#ui-tests-xcuitest-on-linux)). For a standalone device IPA use the control channel and the headless tools above. `apksim --instrument` runs Android test APKs.
