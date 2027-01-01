# Real app selection

We chose these 20 apps before testing. Two revisions changed for build failures before the first Linux results, as recorded below. Keep a failing app or task in the record. Replace an app only for an unresolvable build failure, recording the old pin and the reason here. The sample deliberately covers different kinds of apps. It cannot estimate App Store coverage.

We sampled public iOS projects across interface toolkits, storage engines, size and domain. The inclusion test was a public source licence, an arm64 simulator build recipe requiring no signing identity or credentials, and useful local work on a fresh en_US installation. No app data, account, subscription, server response or test-only seed is supplied. A client can still try background requests. The tasks must work offline. On a reader or player with an empty library the test covers library management or preferences. It says nothing about decoding or content delivery.

Stars are a snapshot from the GitHub repository API on 2026-12-31 Pacific time. Eleven repositories had over 500 stars and a non-bot commit in 2026 on the history leading to the pin. The links point to the exact sources, including the original licences. Aidoku, Go Map!!, NetNewsWire, Pocket Casts and Wikipedia also appear in the [Peach showcase](https://peachsim.com/). Overlap makes a comparison possible but does not imply the same builds or tasks.

| App and source pin | Stars | Why include it |
| --- | ---: | --- |
| [AfterFees 108502e4](https://github.com/thatpicoder/AfterFees/tree/108502e4af5150b2f9f5adc2ef74c6c08bf7de4d) | 1 | A seller’s fee and profit calculator. Checks the effect of shipping costs and a percentage promotion on the payout. Also in the earlier launch study. |
| [Aidoku 8aa4334e](https://github.com/Aidoku/Aidoku/tree/8aa4334ef96210ae3409a77c46ca1ad8407ced44) | 4989 | A manga reader with a local library, categories and reading preferences. Mixes UIKit, SwiftUI, Core Data and packages. |
| [Bark 6480da4b](https://github.com/Finb/Bark/tree/6480da4b204cafcf0d5bdaf7813f749a68e9a179) | 9871 | A notification inbox with local archive settings. UIKit, Realm and a large CocoaPods graph. Delivery itself needs a server and is outside the test. |
| [BookPlayer 7b3bd3e1](https://github.com/TortugaPower/BookPlayer/tree/7b3bd3e11edfb962b0c2de2729aef34563c292a4) | 2315 | An audiobook library with local folder and playback controls. Exercises Core Data and a multi-target media project. |
| [Calculator e2a182cf](https://github.com/Shubham0812/Calculator_UI/tree/e2a182cf2d3785579b31502fbdc8a264c71de62b) | 111 | A four-function keypad with chained operations and a computed display. Checks the result independently of the expression. |
| [Clipbara 9f941e09](https://github.com/mobrava/Clipbara/tree/9f941e099a34e689551dc9efee7fc8c414ca24b2) | 288 | A clipboard manager with SwiftData, pinboards, a keyboard extension and first-use guidance. Exercises the phone target of a desktop-first app. |
| [Dime 1ea91dd9](https://github.com/rafsoh/dimeApp/tree/1ea91dd903c3ff26bb0b62bc68a15716d7e4ea1d) | 1956 | A personal ledger with categories, budgets and reports. Checks a local spending account and a transaction entered on a custom number pad. |
| [FSNotes 9ac1c032](https://github.com/glushchenko/fsnotes/tree/9ac1c03266d1db3c6565273dd0437b014b2f4be3) | 7660 | A Markdown editor backed by files. Checks local notes independently of cloud sync. |
| [GoMap 69b8a83b](https://github.com/bryceco/GoMap/tree/69b8a83b54f541220be616b438ab0da9b3b76343) | 425 | An OpenStreetMap editor. Switch the preset vocabulary independently of the map editor’s language without uploading edits or retrieving tiles. |
| [Habit 457711d5](https://github.com/okmoz/Habit/tree/457711d500bf50626fdbb7260b6a4b00e504c305) | 31 | A small Core Data tracker with per-habit history, charts and custom accessibility labels. |
| [Inpenso cffe086a](https://github.com/VintusS/Inpenso/tree/cffe086a49c085abe8b0081990205033b96e1306) | 102 | An expense tracker with a different data model and entry form from Dime. Tests the separate wallet and category editors backed by SwiftData. |
| [Kiwix 32b4d877](https://github.com/kiwix/kiwix-apple/tree/32b4d877335705bf8e32640799dbce914698bc14) | 857 | An offline archive reader with a C++ dependency and a generated project. Revisit the earlier study with persistent reader preferences. |
| [NetNewsWire e8146d3b](https://github.com/Ranchero-Software/NetNewsWire/tree/e8146d3bb3fc5b5931c5cc7958270abc081bbff6) | 10656 | A large, long-lived RSS client. Checks folder management on the local account without fetching a feed. |
| [NumberTileGame 7c0840a0](https://github.com/austinzheng/iOS-2048/tree/7c0840a0f7bd77b01d6a36778a253f8f4b2e6529) | 335 | Objective-C, storyboards, UIKit gestures and randomized game state. Check play and reset without assuming a tile position. |
| [OpenGpxTracker cd0954ff](https://github.com/merlos/iOS-Open-GPX-Tracker/tree/cd0954ffcd5ae688b76f8b796607c98ea5c6a0eb) | 727 | A UIKit GPS logger. Start and pause a session, save a GPX and check the remembered filename without requiring a particular GPS fix. |
| [OutRun c49cecf4](https://github.com/timfraedrich/OutRun/tree/c49cecf4bd9e297c18adfee27f95803e294c1d55) | 888 | An outdoor workout log with statistics and units. Exercises the profile and unit setup on an isolated installation with Health import skipped. |
| [PocketCasts b988672d](https://github.com/Automattic/pocket-casts-ios/tree/b988672d770111fcc410a5eca9a7cd441662d107) | 1847 | A production podcast client with GRDB and independently configurable rules for played and starred episodes. Use the external contributor configuration. |
| [SyncUps 170bc1ad](https://github.com/pointfreeco/syncups/tree/170bc1ad7b0ec1e64606d7c45c54456a0f26b04c) | 347 | A meeting organizer with a multi-field editor, nested attendees and file persistence. Uses several Swift packages. |
| [ToDos 73ffb1aa](https://github.com/SwiftieDev/SwiftUI-ToDos-App/tree/73ffb1aa7f865f8851771a2742ea80d1954e049e) | 31 | A small SwiftData reminder app. Tests relationships and automatic saving after leaving the editor. |
| [Wikipedia b80afc16](https://github.com/wikimedia/wikipedia-ios/tree/b80afc16bb52253fb453d4424fbbcc396ec69433) | 3497 | A multilingual reference app with extensive localization, UIKit and SwiftUI. Adding a second language during onboarding needs no downloaded article. |

## Reading the flows

The reference is a fresh installation with the driver’s pre-granted permissions. A relaunch in the same flow keeps the local data. The test never enters sign-in details. “Account” in Dime means a local ledger. The archive export in Bark stops at the share sheet. The Apple screenshot shows the JSON filename. Only the share sheet container is accessible in the app. The test neither reads the file nor sends it.

Where the visible name is ambiguous, use the app’s accessibility identifier. Examples include Wikipedia’s language codes in `AccessibilityIdentifiers.swift`, Clipbara’s `collectionButton` and Dime’s `submit`. First-run pages follow the production routes. No demo launch arguments from the apps’ own UI tests are used. A task remains unverified until the same flow passes on Apple’s simulator.

## Build notes

- Dime’s Release build on Xcode 26.3 crashed the Swift compiler during copy propagation in StoreSnapshot for both targets. Keep the same revision and Release configuration with Swift optimization disabled.
- [Aidoku a022832f](https://github.com/Aidoku/Aidoku/tree/a022832f1f73a7e8c50cdedb0402013dc21cc66f) required ContentBuilder, unavailable in Xcode 26.3. The May version has the same category editor under the Aidoku (iOS) scheme.
- [Wikipedia d66122b8](https://github.com/wikimedia/wikipedia-ios/tree/d66122b86613ad694b1f0677ce4885c323b5efef) used vertical bar traits unavailable in Xcode 26.3. The May version sets the language during onboarding, skips analytics and checks the saved preference in Settings.
- Bark, BookPlayer, OpenGpxTracker and PocketCasts also build a watch app. The explicit iOS SDK in the build command makes Xcode try to build the watch targets against iOS. Omit the watch dependency and watch embedding phase from each phone target. Keep all phone sources and extensions.
- Habit lists an unpublished Markdown note as an app resource. Omit the missing resource from the copy phase.
- Bark’s lockfile records a different ImageViewer.swift podspec checksum. Use pod install with the checked-in lockfile, including its pinned git revisions.
- OutRun uses showUncertainty outside the Debug conditional that defines it, so use Debug. The project format 100 cannot be read by Xcode 26.3. Build the original pin with Xcode 27.2 on GitHub’s xcode-27 image. Dime uses the new prominent tab role. BookPlayer and Kiwix also need the newer SDK for GeometryProxy.reservedRegions, and PocketCasts specifies 27.2 as its minimum.
- SyncUps and OutRun failed dependency scanning for host SwiftSyntax macros. SyncUps also failed Swift 6 isolation checking in the speech client. For SyncUps use Swift 5 language mode for the app target. Its setup makes the single implicit self.path reference in the meeting callback explicit, required by this compiler in that mode. Build both projects with the destination selecting the SDK. A global -sdk flag also forces host macro targets onto the iOS SDK. The package sources remain unchanged.

## Apple simulator observations

The hardware keyboard on the Apple reference run changed the case of some words. A final letter with accented variants could leave an accent chooser that consumed the next tap. Use numeric names for affected entries. In several fields the select-all shortcut inserted a literal letter, so use the visible clear button or delete the known characters. An iOS notification prompt over NetNewsWire also stayed up over the following two apps in the same simulator. Run it in its own simulator. The driver cannot dismiss system prompts, so keep a blocked task unverified.

The Xcode 27 image reported no simulator HID client on the first touches. The same simulator binaries can be installed on the macos-15 image for the reference run. PocketCasts initially waits for an online catalogue after skipping interests. Its initial onboarding flag is saved as soon as onboarding appears. The guest task reopens the app from that screen without supplying a catalogue.

## Reproducing the comparison

GitHub Actions built all 20 phone apps for both arm64 targets. The test workflows on the study branch reused [18 paired builds](https://github.com/aglose/apksim-ios-lab/actions/runs/53116217442), [OutRun](https://github.com/aglose/apksim-ios-lab/actions/runs/53145290126) and [SyncUps](https://github.com/aglose/apksim-ios-lab/actions/runs/53150072525). Each pair had the same app revision, scheme, setup, Xcode version and configuration for the simulator and unsigned device builds. A workflow can have a failed Linux job even when its build succeeded. The retained build metadata records each target separately.

Use GitHub’s `xcode-27` image to build BookPlayer, Dime, Kiwix, OutRun and PocketCasts, and `macos-15` for the other builds. Let the destination select the SDK for OutRun and SyncUps as described above. Run all Apple checks with iOS 26.2 on `macos-15`, with NetNewsWire in a separate simulator. These job and SDK choices were made in temporary study workflows. They are needed to repeat the measurements with the shared scripts.

The [results page](../../../docs/ios-real-apps.md) also includes three independent examples from the driver project. For this sample alone, use the following runs. The saved results omit captured screen text and transient paths and addresses. Task outcomes, including failures and unreached steps, come directly from the run artifacts.

| GitHub Actions | Apps counted from that run |
| --- | --- |
| [53164895363](https://github.com/aglose/apksim-ios-lab/actions/runs/53164895363) | AfterFees, Aidoku, Bark, BookPlayer, Calculator, Clipbara, FSNotes, Habit, NetNewsWire, SyncUps |
| [53169276724](https://github.com/aglose/apksim-ios-lab/actions/runs/53169276724) | GoMap, Inpenso, Kiwix, NumberTileGame, OpenGpxTracker, OutRun, PocketCasts, ToDos, Wikipedia |
| [53173810465](https://github.com/aglose/apksim-ios-lab/actions/runs/53173810465) | Dime |

On 1 January 2027, Apple’s simulator passed 73 of 77 tasks across 19 complete flows. Dime passed on the second attempt after a fresh installation. Its flow acknowledges the app’s deferred iCloud notice when present. NetNewsWire’s system notification prompt blocked folder creation on both attempts, leaving four tasks unverified.

Of the 73 tasks with an Apple reference, both Linux targets passed the same 27. Six failed during the task and 40 were never reached. AfterFees, Calculator, Habit, Inpenso, NumberTileGame and ToDos passed in full. Bark passed two of three tasks and Kiwix three of four. This includes persistent edits in Habit and Inpenso and a saved reminder count in ToDos. It does not establish that every feature of these apps works.

## Alternatives considered

- Telegram, Habitica, Simplenote, Ice Cubes and Nextcloud Notes need an account or a server for the central message, task or note workflows.
- Firefox and Firefox Focus would add browser engine and page dependencies. A locally useful reference client was preferred for the multilingual reading slot.
- Delta, Provenance and RetroArch need separately supplied game content. NumberTileGame ships its game in the app.
- Blear needs photos. MiniWatts needs device battery access for its central measurement. Neither is a useful fresh simulator fixture.
- Pass for iOS and KeePassium would require a key store or database setup. No personal vaults or credentials are part of this study.
- Calculator-IOS references a legacy Bugly binary and missing Pods integration. SwiftUI-2048 would duplicate the game without covering Objective-C.
- Vesper has a legacy multi-project build and overlaps FSNotes. AniShelf relies on a remote catalogue for discovery. Habit Calendar and HabitTracker UI overlap Habit, which also has upstream UI tests.
- iSH needs a separate root filesystem build. Isowords and the archived Focus project were also less suitable for the maintenance target.
