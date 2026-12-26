# Handoff: the iOS runner for Linux

State of 26 December 2026. Work is paused; this file says where it stands and how to go on. It and this folder leave the branch before a merge.

- Repository `aglose/apksim-ios-lab`, branch `claude/busy-newton-6q9iaj`, pull request #1 into `ios-support`. Everything there is on that branch.
- The runner is in `experimental/ios-linux-macho`; paths below start there. Read `README.md`, `PLUGINS.md` and `swift/SwiftUI/DESIGN.md` first.

## The task, in the owner's words
- "Make Swift and SwiftUI work on Linux", "build everything out and don't stop until we can run full swift and swiftui ipa apps in linux".
- "Start working on the missing support items in parallel".
- "explore using the similar plugin architecture we using for apksim android for ipasim if there are large images that a user might want but we shouldn't include in the initial support to keep it light weight".

## Rules
1. Push to this branch of the lab repository only. **Never push iOS work to `aglose/apksim`** unless the owner asks. Do not merge or approve PR #1 unasked.
2. **Clean room.** Sources: Apple's public documentation, open-source projects under their licences (pinned, SHA-256, not vendored), names that app binaries import,
   apps that we build with Xcode ourselves, the runner's own logs. Not: the SDK, `.swiftinterface` or `.tbd` files, disassembly or class dumps of other people's
   apps, CoreFoundation's or WebKit's sources, projects that reimplement UIKit, SwiftUI or Combine, nor any of that from memory. Guesses are marked `UNDOCUMENTED`.
3. **Published apps are untrusted:** run them only with `handoff/published-app.sh` (a container without network or privileges), never directly.
4. Commits: the author's GitHub noreply address, no AI attribution, no model names; no private app names, hosts, addresses or credentials.
   `scripts/hooks/check-private` needs the owner's denylist, which no cloud session has: the owner should run
   `scripts/hooks/check-private --commits origin/claude/busy-newton-6q9iaj` on their Mac.
5. `work/autofill` is never read. No test is skipped or weakened to get green. Before a merge the `pr-reviewer` agent reads the pull request (AGENTS.md).

## What works
Unmodified, unencrypted arm64 `.ipa` files in Objective-C, C++ and Swift, with UIKit or SwiftUI; Combine, Charts, SwiftData, StoreKit, HealthKit, App Intents,
Network, JavaScriptCore, Vision's barcodes, Core Data, Metal (translated shaders drawn by the processor) and Flutter apps. 192 test packages from Xcode 16.4, 26.3 and 27.2.

| Plugin (off unless named) | State |
|---|---|
| `opengl`: Mesa, 152 MB | done; Delta, a published emulator, starts with it and is usable; no game was tried |
| `video`: FFmpeg's decoders, 3 MB | done: files, HTTP Live Streaming, sample buffer layers, asset readers, VideoToolbox |
| `web`: WPE WebKit, 460 MB | works: loads, history, delegates, JavaScript, cookies, own schemes, certificates, Safari view, web sign-in. Not finished, see 2 below |

## What came with the last push
- **Streaming and sample buffers:** HLS with pictures (AES-128, live playlists, fragments, transport streams), AVSampleBufferDisplayLayer, renderers and synchronizer, CMTimebase. Two reviews
  found 13 and 25 faults, among them playlists of a hostile server that name files of the device; all are fixed.
- **The web engine** as a plugin, with WKWebView, SFSafariViewController and ASWebAuthenticationSession over it.
- **Traits, conformances, App Intents:** `registerForTraitChanges`, custom traits and overrides; 672 documented conformances that were missing are 57 (`tests/conformances.txt` says why);
  protocol options and metadata in Network; NSItemProvider with Transferable; results of App Intents that show a view. All 23 findings of the review are fixed.
- **Layout, found with Delta:** guides that follow a scroll view, safe areas, layouts that never end, buttons and collections from nibs, a time limit for commands. All 8 findings are fixed.
- No review has read the *fixes* of these last three rounds, nor the runner's side of `web`.

**Checked on this version:** the quick checks below pass; the pull request's description has the result of the full run of `tests/run.py`. CI was green in every job on the version before (510774f8).

## Next, in this order
1. **CI of the last push.** The jobs `image`, `random-input`, `plugins`, `plugin-video`, `plugin-web` and the step "Web pages through the plugin" are new. All packages of
   `ios-swift-fixtures` are built again: take the artifacts, put them into `build/swift-fixtures/` as `NAME-xcodeVERSION.ipa` and run `tests/run.py`. CheckNW and
   CheckCharts have new sources that no Xcode had built before. `mac-native` and `startup-gate` sometimes get no Mac from GitHub and end as cancelled: run them once more.
2. **`web`.**
   - The runner's side has had **no independent review**: `runtime/webengine.c`, `frameworks/System/WebKit/{WebEngine,WebPage,WebRequests}.m`. Do that first, for security.
   - Run `webengine/tests/sandbox.py`, all of `hostile.py`, `protocol.py` and the fuzzer again (`--target web-tests` does all): `extension.c` and `requests.c` changed after their last run.
   - Missing: scroll and zoom in step with `scrollView`, safe area, the 980-point layout, the keyboard in text fields, `nodes`, `tap-text`, `settle` for what is in a page
     (`WKWebView.m`, `WebPage.m`; the helper lists nodes already, `add_nodes` in `webengine/extension.c`); `pageZoom`, content rules, downloads, SwiftUI's `WebView`.
   - Crash and hang of the engine: written, not tested. Capacitor and Cordova apps: not started.
   - Limits: Landlock needs Linux 5.13 (TCP 6.7, signals 6.12), the log line `walls:` says what holds; WebKit's own sandbox is off.
3. **Sound files** (`handoff/audio-files.patch`, applies to this commit): AVAudioFile, ExtAudioFile, AudioConverter, AVAudioConverter. Written, **never compiled to the end**, no tests.
   Then change the checks that expect a refusal (`apps/CheckMediaBuffers`, `apps/CheckAudioEngine`, `swift/fixtures/CheckDeviceAudio`), add checks that write a file and
   read it back, name dotnet/macios (MIT, commit 0ce48694987fcd2d21d3f4562c42b0fe988b29cd, constants) in the third-party notices, and build `AVAssetReaderAudioMixOutput` on `ApxSoundLine`.
4. **Published apps** (28 were tried, `DESIGN.md` section 8). Delta's settings: a UIKit footer in a SwiftUI list is 35 points off centre with 270 points empty below.
   `systemLayoutSizeFittingSize:` gave 1135 x 472 for a width of 393: look at `solve_axes` in `frameworks/UIKit/layout/Engine.m` and `measure` in
   `swift/SwiftUI/Bridge/Representables.swift`. The way there: `tap 62 200; tap-text Settings`, then swipe up, with `--plugin opengl`. Then run the others again and look at every
   picture; known: AltStore's Browse has no picture, Mizu lacks symbols, Agora needs `web`, RetroArch needs more than 600 MB in `/tmp`, Clip asks for a private class.
5. **Names in Apple's libraries.** To write: a tool `tests/symbols.py`, like `tests/conformances.py`: compare `metadata.externalID` of the pages with what our libraries export
   (swift-symbolgraph-extract and `nm`), with `14CoreFoundation7CGFloatV` as `12CoreGraphics7CGFloatV` and `11SwiftUICore` as `7SwiftUI`. Known to be missing: `ecn` and `serviceClass` of
   IP metadata, TCP metadata pacing, `sidecarURL`, `constituentFileURLs`. A name that apps import and code cannot call stays exported (`value(of:)`, `overlays/AVFoundation/names.txt`).
6. **Automatic trait tracking** (iOS 18; base: `ApxTraitsRead` in `frameworks/UIKit/core/UIView.m`), App Intents' resolvers and action buttons (`overlays/AppIntents/Run.swift`), `Observable` on AVPlayer.
7. **Containers** (`handoff/containers.patch`): an older repair of what happens to a child controller's view when it changes its parent, pops or presents in its own context, and of
   animations whose view goes in the same turn. Not finished; it has conflict marks in `UIView.m` and `UIPageViewController.m`.
8. Still missing altogether: map tiles, shaping for scripts other than Arabic, text selection by touch in an app's own text view, the sound of films as an output,
   `ShareLink("title", items:preview:)`, 18 SwiftUI names (`swift/swiftui-missing.txt`). Speed on a real arm64 machine was never measured.

## For the owner to decide
- **Who updates the web engine?** Suggested: a monthly pull request; `plugins/web/update.yml` is written and switched off.
- **Patents:** H.264, HEVC and AAC have patent pools. Ask before publishing an image that holds `video`.
- **On a Mac**, nothing of this has run with a window: `scripts/build.sh && scripts/build-native.sh && python3 scripts/ios-macos-e2e-check.py --strict-uikitmac && python3 scripts/ios-realworld-e2e-check.py`.
- `main` has `--plugin FILE.jar` for Android and this branch `--plugin ID|DIR`: they have to be joined when this goes there (`apksim`, `launch-config.sh`, `check-launch-config.sh`, `launch-options.tsv`).
- `apksim beam` gives visitors no plugins, and says that iOS builds run outside its sandbox: should that stay?

## To be told openly
- Pixels, fonts and symbols are our own; what iOS does where its documentation is silent is a guess (`grep -rn UNDOCUMENTED`).
- Twice an agent saw more than it looked for in the summary of a web search: text of WebKit's source (JavaScriptCore work) and a pull request of another UIKit reimplementation
  (the view around a collection). Neither was opened or used. The agent for Combine said that it remembered something of OpenCombine; `combineLatest`'s order was inferred.
- An app that truncates a film while it plays ends (the file is mapped).

## How to work here
```bash
cd experimental/ios-linux-macho
python3 swift/fetch.py                 # toolchain and sources, 2 GB, once
python3 build.py                       # everything; build.py NAME: one app; build.py host | frameworks | swift. `build.py apps NAME` builds all of them
python3 tests/run.py -j 3 [NAME...]    # on arm64, or through ./run-dev.sh --exec on x86_64; APKSIM_TEST_SLOW=8 under emulation
python3 tests/headers.py; python3 swift/check_abi.py; python3 swift/check_swiftui.py; bash tests/native/run.sh; python3 tests/swift_sdk.py
python3 tests/conformances.py; python3 tests/plugins.py run; python3 tests/loader.py; python3 tests/resources.py; python3 tests/monkey.py -s 15 --seed 11
docker buildx build --platform linux/arm64 --output type=local,dest=plugins --target plugin-opengl -f experimental/ios-linux-macho/Dockerfile .    # from the root; also plugin-video, plugin-web
```
- Swift apps for the check with Xcode are in `swift/fixtures/`; a push that touches them starts Xcode 16.4, 26.3 and 27.2 on GitHub (15-30 minutes). A new push cancels a running one.
- Layouts of public types: `tests/layouts.py` compares LayoutProbe from Xcode with ours. To tell a guess from a fact, make our type larger for one run: a frozen type's size does not follow.
- The first picture of `web` under emulation is white for 10 to 20 seconds: that is time and no fault.
- Under emulation a full run of `tests/run.py` takes 40 minutes on 4 cores; the test ends an app that needs more than 1500 MB and then seems to hang.
