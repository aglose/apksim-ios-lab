# Real app selection

These 20 source revisions were fixed before running this study. Keep a failing app or task in the record. Replace an app only for an unresolvable build failure, recording the old pin and the reason here. This is a purposive sample, not an estimate of App Store coverage.

We sampled public iOS projects across interface toolkits, storage engines, size and domain. The inclusion test was a public source licence, a plausible unsigned arm64 simulator build without credentials, and useful local work on a fresh en_US installation. A build recipe is a hypothesis until built. No app data, account, subscription, server response or test-only seed is supplied. A client can still try background requests. The tasks must work offline. On a reader or player with an empty library this measures library management or preferences, not decoding or content delivery.

Stars are a snapshot from the GitHub repository API on 2026-12-31 Pacific time. Eleven repositories had over 500 stars and 2026 activity. The links point to the exact sources, including the original licences. Aidoku, Go Map!!, NetNewsWire, Pocket Casts and Wikipedia also appear in the [Peach showcase](https://peachsim.com/). Overlap makes a comparison possible but does not imply the same builds or tasks.

| App and source pin | Stars | Why include it |
| --- | ---: | --- |
| [AfterFees 108502e4](https://github.com/thatpicoder/AfterFees/tree/108502e4af5150b2f9f5adc2ef74c6c08bf7de4d) | 1 | A seller’s fee and profit calculator. Numeric text fields and category rules, unlike a keypad. Also in the earlier launch study. |
| [Aidoku a022832f](https://github.com/Aidoku/Aidoku/tree/a022832f1f73a7e8c50cdedb0402013dc21cc66f) | 4989 | A manga reader with a local library, categories and reading preferences. Mixes UIKit, SwiftUI, Core Data and packages. |
| [Bark 6480da4b](https://github.com/Finb/Bark/tree/6480da4b204cafcf0d5bdaf7813f749a68e9a179) | 9871 | A notification inbox with local archive settings. UIKit, Realm and a large CocoaPods graph. Delivery itself needs a server and is outside the test. |
| [BookPlayer 7b3bd3e1](https://github.com/TortugaPower/BookPlayer/tree/7b3bd3e11edfb962b0c2de2729aef34563c292a4) | 2315 | An audiobook library with local folder and playback controls. Exercises Core Data and a multi-target media project. |
| [Calculator e2a182cf](https://github.com/Shubham0812/Calculator_UI/tree/e2a182cf2d3785579b31502fbdc8a264c71de62b) | 111 | A four-function keypad with chained operations and a computed display. Checks the result independently of the expression. |
| [Clipbara 9f941e09](https://github.com/mobrava/Clipbara/tree/9f941e099a34e689551dc9efee7fc8c414ca24b2) | 288 | A clipboard manager with SwiftData, pinboards, a keyboard extension and first-use guidance. Exercises the phone target of a desktop-first app. |
| [Dime 1ea91dd9](https://github.com/rafsoh/dimeApp/tree/1ea91dd903c3ff26bb0b62bc68a15716d7e4ea1d) | 1956 | A personal ledger with categories, budgets and reports. Tests financial entry and chart summaries on local data. |
| [FSNotes 9ac1c032](https://github.com/glushchenko/fsnotes/tree/9ac1c03266d1db3c6565273dd0437b014b2f4be3) | 7660 | A Markdown editor backed by files. Checks local notes independently of cloud sync. |
| [GoMap 69b8a83b](https://github.com/bryceco/GoMap/tree/69b8a83b54f541220be616b438ab0da9b3b76343) | 425 | An OpenStreetMap editor. Its local map display choices and GPX tools work without uploading edits or retrieving tiles. |
| [Habit 457711d5](https://github.com/okmoz/Habit/tree/457711d500bf50626fdbb7260b6a4b00e504c305) | 31 | A small Core Data tracker with per-habit history, charts and custom accessibility labels. |
| [Inpenso cffe086a](https://github.com/VintusS/Inpenso/tree/cffe086a49c085abe8b0081990205033b96e1306) | 102 | An expense tracker with a different data model and entry form from Dime. Useful for checking category totals independently. |
| [Kiwix 32b4d877](https://github.com/kiwix/kiwix-apple/tree/32b4d877335705bf8e32640799dbce914698bc14) | 857 | An offline archive reader with a C++ dependency and a generated project. Revisit the earlier study with persistent reader preferences. |
| [NetNewsWire e8146d3b](https://github.com/Ranchero-Software/NetNewsWire/tree/e8146d3bb3fc5b5931c5cc7958270abc081bbff6) | 10656 | A large, long-lived RSS client. Local folders and account organization exercise SQLite-backed storage without fetching a feed. |
| [NumberTileGame 7c0840a0](https://github.com/austinzheng/iOS-2048/tree/7c0840a0f7bd77b01d6a36778a253f8f4b2e6529) | 335 | Objective-C, storyboards, UIKit gestures and randomized game state. Check play and reset without assuming a tile position. |
| [OpenGpxTracker cd0954ff](https://github.com/merlos/iOS-Open-GPX-Tracker/tree/cd0954ffcd5ae688b76f8b796607c98ea5c6a0eb) | 727 | A UIKit GPS logger. Route settings, map sources and local file controls need neither a recorded location nor a tile service. |
| [OutRun c49cecf4](https://github.com/timfraedrich/OutRun/tree/c49cecf4bd9e297c18adfee27f95803e294c1d55) | 888 | An outdoor workout log with statistics and units. Separates local history and configuration from live GPS and Health access. |
| [PocketCasts b988672d](https://github.com/Automattic/pocket-casts-ios/tree/b988672d770111fcc410a5eca9a7cd441662d107) | 1847 | A production podcast client with GRDB, local playlists and playback preferences. Use the external contributor configuration. |
| [SyncUps 170bc1ad](https://github.com/pointfreeco/syncups/tree/170bc1ad7b0ec1e64606d7c45c54456a0f26b04c) | 347 | A meeting organizer with a multi-field editor, nested attendees and file persistence. Uses several Swift packages. |
| [ToDos 73ffb1aa](https://github.com/SwiftieDev/SwiftUI-ToDos-App/tree/73ffb1aa7f865f8851771a2742ea80d1954e049e) | 31 | A small SwiftData reminder app. Tests relationships and automatic saving after leaving the editor. |
| [Wikipedia d66122b8](https://github.com/wikimedia/wikipedia-ios/tree/d66122b86613ad694b1f0677ce4885c323b5efef) | 3497 | A multilingual reference app with extensive localization, UIKit and SwiftUI. Language and feed customization work without downloading an article. |

## Alternatives considered

- Telegram, Habitica, Simplenote, Ice Cubes and Nextcloud Notes need an account or a server for the central message, task or note workflows.
- Firefox and Firefox Focus would add browser engine and page dependencies. A locally useful reference client was preferred for the multilingual reading slot.
- Delta, Provenance and RetroArch need separately supplied game content. NumberTileGame ships its game in the app.
- Blear needs photos. MiniWatts needs device battery access for its central measurement. Neither is a useful fresh simulator fixture.
- Pass for iOS and KeePassium would require a key store or database setup. No personal vaults or credentials are part of this study.
- Calculator-IOS references a legacy Bugly binary and missing Pods integration. SwiftUI-2048 would duplicate the game without covering Objective-C.
- Vesper has a legacy multi-project build and overlaps FSNotes. AniShelf relies on a remote catalogue for discovery. Habit Calendar and HabitTracker UI overlap Habit, which also has upstream UI tests.
- iSH needs a separate root filesystem build. Isowords and the archived Focus project were also less suitable for the maintenance target.
