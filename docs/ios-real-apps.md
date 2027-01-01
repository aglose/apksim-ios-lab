# Real iOS apps on the Linux runner

<!-- Made by experimental/ios-linux-macho/realapps/report.py from results.json beside it. Change those, not this page. -->

Published open-source iOS apps, built by Xcode from a fixed commit of their own repositories and used as a person would: taps, typing and
swipes, and then a look at whether the thing is there, often after a relaunch. The same file and the same steps run on Apple's iOS Simulator and
on [the Linux runner](../experimental/ios-linux-macho/README.md), which has none of Apple's frameworks.

## Result

**34 of 87 tasks that work on Apple's simulator work on Linux too**, in 22 apps. 7 apps do all of their tasks there.

| | Tasks |
|---|---:|
| Work on both | 34 |
| Work on Apple's simulator and fail on Linux | 8 |
| Work on Apple's simulator and are not reached on Linux: the app did not start, or ended or stopped in a task before | 45 |
| Fail on Apple's simulator: a faulty flow or build, which counts neither way | 4 |
| No result from Apple's simulator (no run, no build, or the app did not start there), so not counted | 0 |
| No result from Linux, so not counted | 0 |
| All, in 23 apps | 91 |

The build for a real device (`iphoneos`, unsigned) ran on Linux as well, where it could be made: 34 of 87 such tasks.

A run with a failure is repeated once from a fresh install, on both alike, and the better one counts, the first if they are alike. On Linux 16 apps repeated, 0 of them with the second run counted; on Apple's simulator 3 apps repeated, 2 of them with the second run counted. "2nd try" marks the tasks of a second run that counts.

## Apps

| App | Interface | License | Commit | Linux | First frame, Linux / Apple | Peak memory, Linux / Apple |
|---|---|---|---|---|---|---|
| [AfterFees](#afterfees) | SwiftUI | GPL-3.0-only | [108502e4](https://github.com/thatpicoder/AfterFees/tree/108502e4af5150b2f9f5adc2ef74c6c08bf7de4d) | 3 of 3 | 47 ms / 23 s | 82 MB / 304 MB |
| [Aidoku](#aidoku) | mixed | GPL-3.0-only | [8aa4334e](https://github.com/Aidoku/Aidoku/tree/8aa4334ef96210ae3409a77c46ca1ad8407ced44) | 0 of 4 | – / 12 s | – / 385 MB |
| [Bark](#bark) | UIKit | MIT | [6480da4b](https://github.com/Finb/Bark/tree/6480da4b204cafcf0d5bdaf7813f749a68e9a179) | 2 of 3 | 172 ms / 14 s | 158 MB / 321 MB |
| [BookPlayer](#bookplayer) | mixed | GPL-3.0-only | [7b3bd3e1](https://github.com/TortugaPower/BookPlayer/tree/7b3bd3e11edfb962b0c2de2729aef34563c292a4) | 0 of 4 | – / 7900 ms | – / 404 MB |
| [Calculator](#calculator) | SwiftUI | MIT | [e2a182cf](https://github.com/Shubham0812/Calculator_UI/tree/e2a182cf2d3785579b31502fbdc8a264c71de62b) | 4 of 4 | 39 ms / 8400 ms | 88 MB / 258 MB |
| [CardDecks](#carddecks) | ObjC | MIT | [378584bc](https://github.com/aharren/CardDecks/tree/378584bc0ec11c5045bf64e709aa4c1c63133a30) | 0 of 5 | – / 15 s | – / 290 MB |
| [Clipbara](#clipbara) | SwiftUI | GPL-3.0-only | [9f941e09](https://github.com/mobrava/Clipbara/tree/9f941e099a34e689551dc9efee7fc8c414ca24b2) | 0 of 4 | – / 8300 ms | – / 345 MB |
| [Dime](#dime) | SwiftUI | GPL-3.0-only | [1ea91dd9](https://github.com/rafsoh/dimeApp/tree/1ea91dd903c3ff26bb0b62bc68a15716d7e4ea1d) | 0 of 5 | – / 10 s | – / 404 MB |
| [FSNotes](#fsnotes) | UIKit | MIT | [9ac1c032](https://github.com/glushchenko/fsnotes/tree/9ac1c03266d1db3c6565273dd0437b014b2f4be3) | 0 of 4 | – / 8200 ms | – / 358 MB |
| [GoMap](#gomap) | UIKit | ISC | [69b8a83b](https://github.com/bryceco/GoMap/tree/69b8a83b54f541220be616b438ab0da9b3b76343) | 0 of 3 | – / 8500 ms | – / 313 MB |
| [Habit](#habit) | SwiftUI | MIT | [457711d5](https://github.com/okmoz/Habit/tree/457711d500bf50626fdbb7260b6a4b00e504c305) | 4 of 4 | 51 ms / 7300 ms | 124 MB / 350 MB |
| [HexaCalc](#hexacalc) | UIKit | MIT | [0c85befa](https://github.com/AnthonyH93/HexaCalc/tree/0c85befa8ff470924eaae18ac712fa0194bd0ade) | 2 of 4 | 65 ms / 17 s | 86 MB / 268 MB |
| [Inpenso](#inpenso) | SwiftUI | MIT | [cffe086a](https://github.com/VintusS/Inpenso/tree/cffe086a49c085abe8b0081990205033b96e1306) | 4 of 4 | 152 ms / 12 s | 122 MB / 352 MB |
| [Kiwix](#kiwix) | mixed | GPL-3.0-or-later | [32b4d877](https://github.com/kiwix/kiwix-apple/tree/32b4d877335705bf8e32640799dbce914698bc14) | 3 of 4 | 184 ms / 11 s | 205 MB / 403 MB |
| [MrTip](#mrtip) | SwiftUI | MIT | [9abfb38c](https://github.com/csprasad/Mr-Tip/tree/9abfb38c122b0fb60730001ec3de5b667bebf4c8) | 5 of 5 | 127 ms / 13 s | 114 MB / 324 MB |
| [NetNewsWire](#netnewswire) | mixed | MIT | [e8146d3b](https://github.com/Ranchero-Software/NetNewsWire/tree/e8146d3bb3fc5b5931c5cc7958270abc081bbff6) | not counted | – / – | – / – |
| [NumberTileGame](#numbertilegame) | ObjC | MIT | [7c0840a0](https://github.com/austinzheng/iOS-2048/tree/7c0840a0f7bd77b01d6a36778a253f8f4b2e6529) | 3 of 3 | 22 ms / 6200 ms | 34 MB / 220 MB |
| [OpenGpxTracker](#opengpxtracker) | UIKit | GPL-3.0-or-later | [cd0954ff](https://github.com/merlos/iOS-Open-GPX-Tracker/tree/cd0954ffcd5ae688b76f8b796607c98ea5c6a0eb) | 0 of 4 | – / 6200 ms | – / 315 MB |
| [OutRun](#outrun) | SwiftUI | GPL-3.0-or-later | [c49cecf4](https://github.com/timfraedrich/OutRun/tree/c49cecf4bd9e297c18adfee27f95803e294c1d55) | 0 of 4 | – / 6800 ms | – / 420 MB |
| [PocketCasts](#pocketcasts) | mixed | MPL-2.0 | [b988672d](https://github.com/Automattic/pocket-casts-ios/tree/b988672d770111fcc410a5eca9a7cd441662d107) | 0 of 4 | – / 9300 ms | – / 395 MB |
| [SyncUps](#syncups) | SwiftUI | MIT | [170bc1ad](https://github.com/pointfreeco/syncups/tree/170bc1ad7b0ec1e64606d7c45c54456a0f26b04c) | 0 of 4 | – / 7500 ms | – / 332 MB |
| [ToDos](#todos) | SwiftUI | MIT | [73ffb1aa](https://github.com/SwiftieDev/SwiftUI-ToDos-App/tree/73ffb1aa7f865f8851771a2742ea80d1954e049e) | 4 of 4 | 56 ms / 7100 ms | 86 MB / 335 MB |
| [Wikipedia](#wikipedia) | mixed | MIT | [b80afc16](https://github.com/wikimedia/wikipedia-ios/tree/b80afc16bb52253fb453d4424fbbcc396ec69433) | 0 of 4 | – / 6400 ms | – / 405 MB |

The times and sizes are no race. Apple's time is from `simctl launch` to the first window on a hosted Mac, for the first app of each Mac soon after the
simulator's boot: most of it is that Mac, and it says nothing of an iPhone or of a simulator at rest. "Launched twice" means that `simctl` gave no answer
for two minutes and was asked again, which leaves no time worth giving. Apple's memory is without the simulator's own processes; on Linux the one process
has the frameworks in it. Each is the figure of one run, and an app of which no task worked has none.

## Tasks

### AfterFees

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `estimate`: Estimate proceeds on a hundred dollar sale. | yes | yes | yes |
| `shipping`: Include ten dollars of shipping in the payout estimate. | yes | yes | yes |
| `promote`: Price a promoted listing at the default five percent rate. | yes | yes | yes |

### Aidoku

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `category`: Give the empty library a reading category. | yes | **no** | **no** |
| `rename`: Rename the category from its context menu. | yes | not reached | not reached |
| `restore`: Reopen library preferences to check the saved category. | yes | not reached | not reached |
| `delete`: Delete the category without fetching any titles. | yes | not reached | not reached |

- Linux, `category`: 'Categories' did not appear by scrolling up
- Linux, build for the device, `category`: the same

### Bark

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `archive`: Turn off automatic message archiving. | yes | yes | yes |
| `restore`: Check the stored preference and turn archiving back on. | yes | yes | yes |
| `backup`: Open the share sheet for the local message history export. | yes | **no** | **no** |

- Linux, `backup`: 'ActivityListView' did not appear in 10 s
- Linux, build for the device, `backup`: the same

### BookPlayer

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `folder`: Create an audiobook folder in the empty library. | yes | not reached | not reached |
| `series`: Organize a series in a nested folder. | yes | not reached | not reached |
| `restore`: Navigate back into the saved series after a relaunch. | yes | not reached | not reached |
| `import`: Inspect the available import options in the series folder. | yes | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[__NSCFString stringByAppendingPathComponent:]: nil argument' \| [apksim] known gaps in this run: constant AVMetadataID3MetadataKeyAlbumTitle, constant AVMetadataID3MetadataKeyOriginalAlbumTitle, constant AVMetadataIdentifierID3MetadataBand, constant AVMetadata…
- Linux, crash: [apksim] exit 134: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[__NSCFString stringByAppendingPathComponent:]: nil argument' \| [apksim] known gaps in this run: constant AVMetadataID3MetadataKeyAlbumTitle, constant AVMetadataID3MetadataKeyOriginalAlbumTi…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[__NSCFString stringByAppendingPathComponent:]: nil argument' \| [apksim] known gaps in this run: constant AVMetadataID3MetadataKeyAlbumTitle, constant AVMetadataID3MetadataKeyOriginalAlbumTitle, constant AVMetadataIdentifierID3MetadataBand, constant AVMetadata…
- Linux, build for the device, crash: [apksim] exit 134: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[__NSCFString stringByAppendingPathComponent:]: nil argument' \| [apksim] known gaps in this run: constant AVMetadataID3MetadataKeyAlbumTitle, constant AVMetadataID3MetadataKeyOriginalAlbumTi…

### Calculator

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `multiply`: Calculate the number of items in three dozen. | yes | yes | yes |
| `subtract`: Subtract a discount from the previous result. | yes | yes | yes |
| `correct`: Clear the display and replace an incorrect operation before evaluating. | yes | yes | yes |
| `negative`: Negate the result and check the signed display. | yes | yes | yes |

### CardDecks

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `decks`: Closes the release notes of the first start; the decks that come with the app are in the list | yes (2nd try) | **no** | **no** |
| `add-deck`: Adds a deck, which is at the end of the list without cards, also after a relaunch | yes (2nd try) | not reached | not reached |
| `add-card`: Adds a card to that deck and writes a text on it, which is in the deck's list | yes (2nd try) | not reached | not reached |
| `show-card`: The deck shows its card with that text, also after a relaunch | yes (2nd try) | not reached | not reached |
| `delete-deck`: Deletes the deck by a swipe over its row; it is gone, also after a relaunch, and the others are still there | yes (2nd try) | not reached | not reached |

- Linux, `decks`: 'Release Notes' did not appear in 10 s
- Linux, build for the device, `decks`: the same

### Clipbara

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `organize`: Skip optional setup and make a pinboard for the year. | yes | not reached | not reached |
| `rename`: Rename the board using its row menu. | yes | not reached | not reached |
| `restore`: Reopen the pinboard chooser after relaunch. | yes | not reached | not reached |
| `delete`: Confirm removal of the pinboard. | yes | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: the app called the function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization, which the Linux runner does not have \| [apksim] known gaps in this run: constant CKCurrentUserDefaultName, constant CKErrorDomain, class CKAsset, class CKContainer, class CKRecord, class CKRecordID, class CKRecordZone, class CKRecordZoneID, class CKSer…
- Linux, crash: [apksim] fatal: the app called the function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization, which the Linux runner does not have \| [apksim] exit 134: the app called the function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization, which the Linux runner does n…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: the app called the function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization, which the Linux runner does not have \| [apksim] known gaps in this run: constant CKCurrentUserDefaultName, constant CKErrorDomain, class CKAsset, class CKContainer, class CKRecord, class CKRecordID, class CKRecordZone, class CKRecordZoneID, class CKSer…
- Linux, build for the device, crash: [apksim] fatal: the app called the function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization, which the Linux runner does not have \| [apksim] exit 134: the app called the function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization, which the Linux runner does n…

### Dime

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `account`: Create a separate local spending account during setup. | yes (2nd try) | not reached | not reached |
| `categories`: Check Food in the starter categories and skip the reminder prompt. | yes (2nd try) | not reached | not reached |
| `expense`: Log a $125 expense and find its amount and receipt number in the log. | yes (2nd try) | not reached | not reached |
| `rename`: Rename the spending account in settings. | yes (2nd try) | not reached | not reached |
| `restore`: Check the expense and renamed ledger after relaunch. | yes (2nd try) | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: native crash: Segmentation fault in dime.debug.dylib`sentrycrashdl_getBinaryImageForHeader + 48 \| [apksim] known gaps in this run: constant CKAccountChangedNotification, constant CKErrorDomain, constant CKPartialErrorsByItemIDKey, constant NSSQLiteErrorDomain, class CKContainer, class INEnumResolutionResult, libswiftFoundation.dylib in Swift, for d…
- Linux, crash: [apksim] gap: function task_set_exception_ports \| [apksim] exit 134: native crash: Segmentation fault in dime.debug.dylib`sentrycrashdl_getBinaryImageForHeader + 48 \| [apksim] known gaps in this run: constant CKAccountChangedNotification, constant CKErrorDomain, constant CKPartialErrorsByItemIDKey,…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: native crash: Segmentation fault in dime.debug.dylib`sentrycrashdl_getBinaryImageForHeader + 48 \| [apksim] known gaps in this run: constant CKAccountChangedNotification, constant CKErrorDomain, constant CKPartialErrorsByItemIDKey, constant NSSQLiteErrorDomain, class CKContainer, class INEnumResolutionResult, libswiftFoundation.dylib in Swift, for d…
- Linux, build for the device, crash: [apksim] gap: function task_set_exception_ports \| [apksim] exit 134: native crash: Segmentation fault in dime.debug.dylib`sentrycrashdl_getBinaryImageForHeader + 48 \| [apksim] known gaps in this run: constant CKAccountChangedNotification, constant CKErrorDomain, constant CKPartialErrorsByItemIDKey,…

### FSNotes

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `create`: Create a Markdown note by submitting the search field. | yes | **no** | **no** |
| `search`: Search by part of the title after relaunching. | yes | not reached | not reached |
| `pin`: Pin the result and verify its changed menu command. | yes | not reached | not reached |
| `remove`: Trash the pinned note and check that search no longer finds it. | yes | not reached | not reached |

- Linux, `create`: 'Close' did not appear in 10 s
- Linux, build for the device, `create`: the same

### GoMap

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `presets`: Choose French for OpenStreetMap presets only. | yes | not reached | not reached |
| `restore`: Verify that the preset override survives a relaunch. | yes | not reached | not reached |
| `automatic`: Restore the system language for map editing. | yes | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[NSExpression operand] is not defined for an expression of type 4'
- Linux, crash: #3 libc++.1.dylib`_ZN10__cxxabiv1L12failed_throwEPNS_15__cxa_exceptionE + 28 \| #5 apksim-ios-linux`objc_exception_throw + 248 \| [apksim] exit 134: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[NSExpression operand] is not defined for an expression of typ…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[NSExpression operand] is not defined for an expression of type 4'
- Linux, build for the device, crash: #3 libc++.1.dylib`_ZN10__cxxabiv1L12failed_throwEPNS_15__cxa_exceptionE + 28 \| #5 apksim-ios-linux`objc_exception_throw + 248 \| [apksim] exit 134: *** Terminating app due to uncaught exception 'NSInvalidArgumentException', reason: '*** -[NSExpression operand] is not defined for an expression of typ…

### Habit

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `create`: Create a habit named 10000 for a step goal. | yes | yes | yes |
| `review`: Inspect the daily schedule and completion history. | yes | yes | yes |
| `edit`: Rename the habit to 12000 and check it after restarting. | yes | yes | yes |
| `delete`: Remove the habit and verify the change after relaunch. | yes | yes | yes |

### HexaCalc

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `calculate`: Adds 10 and 32 in hexadecimal: 42 | yes | yes | yes |
| `convert`: The result is there on the other tabs, in binary and as 66 in decimal | yes | yes | yes |
| `history`: The calculation is in the history, also after a relaunch | yes | **no** | **no** |
| `hide-tab`: Switches the binary tab off in the settings; it is gone, also after a relaunch | yes | not reached | not reached |

- Linux, `history`: the app ended (status 134) during `home`: HexaCalc/AppDelegate.swift:149: Fatal error: Unresolved error Error Domain=NSCocoaErrorDomain Code=134080 "No managed object model was found." UserInfo={NSLocalizedDescription=No managed object model was found.}, ["NSLocalizedDescription": No managed object model was found.]
- Linux, build for the device, `history`: the same

### Inpenso

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `wallet`: Create a bank wallet for the year. | yes | yes | yes |
| `rename`: Rename the wallet for the following year. | yes | yes | yes |
| `category`: Add a custom spending category for a future year. | yes | yes | yes |
| `restore`: Verify both customizations in their respective lists. | yes | yes | yes |

### Kiwix

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `downloads`: Check pending archive downloads from the initial catalogue. | yes | yes | yes |
| `theme`: Choose a dark reading theme. | yes | yes | yes |
| `restore`: Check the theme in a new reader session. | yes | yes | yes |
| `bookmarks`: Check saved pages independently of the catalogue. | yes | **no** | **no** |

- Linux, `bookmarks`: 'More' did not appear in 10 s
- Linux, build for the device, `bookmarks`: the same

### MrTip

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `calculate`: A bill of 80.00 with the tip of 18 % that is set comes to 94.40, for two people 47.20 each; 20 % makes it 48.00 each | yes | yes | yes |
| `save`: Saves the bill, which is in the list of past bills, also after a relaunch | yes | yes | yes |
| `details`: Opens the saved bill: subtotal, tip and share are those of the calculation | yes | yes | yes |
| `currency`: Changes the currency to euros, which is kept over a relaunch | yes | yes | yes |
| `delete`: Deletes the bill after a question; the list is empty, also after a relaunch | yes | yes | yes |

### NetNewsWire

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `folder`: Make a folder for feeds on the local account. *(not counted)* | **no** | not reached | not reached |
| `rename`: Rename the folder from its context menu. *(not counted)* | not reached | not reached | not reached |
| `restore`: Verify the new name after restarting the reader. *(not counted)* | not reached | not reached | not reached |
| `delete`: Delete the empty feed folder. *(not counted)* | not reached | not reached | not reached |

- Apple's simulator, `folder`: 'Add Folder' did not appear in 10 s
- Linux, did not start: the app ended (status 134) during `settle 6000`: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Sw
- Linux, crash: [apksim] fatal: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Swift.String, image: Swift.Optional&lt;__C.UIImage>, action: ObjectiveC.Selector, input: Swift.String, modifierFlags: __C.UIKeyModifierFlags, propertyList: Swift.Optional&lt;Any>, alternates: Swift.Array&lt;__C.UIC…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Sw
- Linux, build for the device, crash: [apksim] fatal: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Swift.String, image: Swift.Optional&lt;__C.UIImage>, action: ObjectiveC.Selector, input: Swift.String, modifierFlags: __C.UIKeyModifierFlags, propertyList: Swift.Optional&lt;Any>, alternates: Swift.Array&lt;__C.UIC…

### NumberTileGame

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `play`: Start a game with two tiles and a zero score. | yes | yes | yes |
| `merge`: Swipe until two matching tiles merge and score points. | yes | yes | yes |
| `new-game`: Start over after quitting and check that the old score is gone. | yes | yes | yes |

### OpenGpxTracker

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `record`: Start a GPS logging session, then pause it. | yes | not reached | not reached |
| `resume`: Resume the paused session and reopen the save dialog. | yes | not reached | not reached |
| `save`: Save a named GPX and check its suggested name when saving again. | yes | not reached | not reached |
| `reset`: Cancel the second save and discard the active session. | yes | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: native crash: Trace/breakpoint trap in OpenGpxTracker`$s14OpenGpxTracker10GPXMapViewC14layoutSubviewsyyF + 692
- Linux, crash: [apksim] fatal: native crash: Trace/breakpoint trap in OpenGpxTracker`$s14OpenGpxTracker10GPXMapViewC14layoutSubviewsyyF + 692 (address &lt;address>) \| [apksim] exit 134: native crash: Trace/breakpoint trap in OpenGpxTracker`$s14OpenGpxTracker10GPXMapViewC14layoutSubviewsyyF + 692
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: native crash: Trace/breakpoint trap in OpenGpxTracker`$s14OpenGpxTracker10GPXMapViewC14layoutSubviewsyyF + 692
- Linux, build for the device, crash: [apksim] fatal: native crash: Trace/breakpoint trap in OpenGpxTracker`$s14OpenGpxTracker10GPXMapViewC14layoutSubviewsyyF + 692 (address &lt;address>) \| [apksim] exit 134: native crash: Trace/breakpoint trap in OpenGpxTracker`$s14OpenGpxTracker10GPXMapViewC14layoutSubviewsyyF + 692

### OutRun

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `profile`: Set up a named local profile and skip Health import. | yes | **no** | **no** |
| `units`: Verify metric distance and speed in the workout settings. | yes | not reached | not reached |
| `edit`: Change the display name in the saved profile. | yes | not reached | not reached |
| `restore`: Verify the local profile after leaving the app. | yes | not reached | not reached |

- Linux, `profile`: the app ended (status 134) during `settle 6000`: the app called the function (extension in Foundation):__C.NSUnitMass.init(forLocale: Foundation.Locale, usage: Foundation.MeasurementFormatUnitUsage&lt;__C.NSUnitMass>) -> __C.NSUnitMass, which the Linux runner does not hav
- Linux, build for the device, `profile`: the same

### PocketCasts

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `guest`: Decline interests and reopen as a guest from the offline recommendations screen. | yes | not reached | not reached |
| `archive`: Keep played episodes for a day. | yes | not reached | not reached |
| `starred`: Include starred episodes in the archive rule. | yes | not reached | not reached |
| `restore`: Check both archive settings after relaunch. | yes | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Sw
- Linux, crash: [apksim] fatal: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Swift.String, image: Swift.Optional&lt;__C.UIImage>, action: ObjectiveC.Selector, input: Swift.String, modifierFlags: __C.UIKeyModifierFlags, propertyList: Swift.Optional&lt;Any>, alternates: Swift.Array&lt;__C.UIC…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Sw
- Linux, build for the device, crash: [apksim] fatal: the app called the function (extension in UIKit):__C.UIKeyCommand.init(title: Swift.String, image: Swift.Optional&lt;__C.UIImage>, action: ObjectiveC.Selector, input: Swift.String, modifierFlags: __C.UIKeyModifierFlags, propertyList: Swift.Optional&lt;Any>, alternates: Swift.Array&lt;__C.UIC…

### SyncUps

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `create`: Create a meeting with a month as its title and two participant IDs. | yes | **no** | **no** |
| `edit`: Rename the meeting without losing either attendee. | yes | not reached | not reached |
| `restore`: Reopen the saved meeting and verify both participant IDs. | yes | not reached | not reached |
| `delete`: Confirm deletion and check that the meeting stays gone. | yes | not reached | not reached |

- Linux, `create`: 'Add' did not appear in 10 s
- Linux, build for the device, `create`: the same

### ToDos

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `create`: Create a reminder list from the empty state. | yes | yes | yes |
| `second`: Add a second list and open its reminder editor. | yes | yes | yes |
| `restore`: Check that both lists survive a relaunch. | yes | yes | yes |
| `reminder`: Add a reminder and check the saved count in its list after relaunch. | yes | yes | yes |

### Wikipedia

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `languages`: Review the initial language selected for en_US. | yes | not reached | not reached |
| `add`: Find and add French to the preferred Wikipedias. | yes | not reached | not reached |
| `finish`: Skip analytics and check the empty saved library. | yes | not reached | not reached |
| `restore`: Verify French in My languages after relaunch. | yes | not reached | not reached |

- Linux, did not start: the app ended (status 134) during `settle 6000`: the app called the function (extension in UIKit):__C.UIViewController.registerForTraitChanges&lt;A where A: __C.UITraitEnvironment>(_: Swift.Array&lt;UIKit.UITraitDefinition.Type>, handler: (A, __C.UITraitCollection) -> ()) -> __C.UITraitChangeRegistration, which the Linux runner
- Linux, crash: [apksim] fatal: the app called the function (extension in UIKit):__C.UIViewController.registerForTraitChanges&lt;A where A: __C.UITraitEnvironment>(_: Swift.Array&lt;UIKit.UITraitDefinition.Type>, handler: (A, __C.UITraitCollection) -> ()) -> __C.UITraitChangeRegistration, which the Linux runner does not…
- Linux, build for the device, did not start: the app ended (status 134) during `settle 6000`: the app called the function (extension in UIKit):__C.UIViewController.registerForTraitChanges&lt;A where A: __C.UITraitEnvironment>(_: Swift.Array&lt;UIKit.UITraitDefinition.Type>, handler: (A, __C.UITraitCollection) -> ()) -> __C.UITraitChangeRegistration, which the Linux runner
- Linux, build for the device, crash: [apksim] fatal: the app called the function (extension in UIKit):__C.UIViewController.registerForTraitChanges&lt;A where A: __C.UITraitEnvironment>(_: Swift.Array&lt;UIKit.UITraitDefinition.Type>, handler: (A, __C.UITraitCollection) -> ()) -> __C.UITraitChangeRegistration, which the Linux runner does not…

## Known gaps

What the Linux runner itself wrote down as missing while these apps ran (`gaps`), whether or not a task failed by it:

- class CKContainer: Clipbara, Dime, NetNewsWire
- constant CKErrorDomain: Clipbara, Dime, NetNewsWire
- PhotosUI.PHPickerViewControllerDelegate.picker(_: __C.PHPickerViewController, didFinishPicking: Swift.Array&lt;PhotosUI.PHPickerResult>) -> (): Aidoku, FSNotes
- StoreKit: no App Store service: BookPlayer, OutRun
- class CKRecord: Clipbara, NetNewsWire
- class CKRecordID: Clipbara, NetNewsWire
- class CKRecordZone: Clipbara, NetNewsWire
- class CKRecordZoneID: Clipbara, NetNewsWire
- class CKServerChangeToken: Clipbara, NetNewsWire
- class INEnumResolutionResult: Dime, PocketCasts
- class PHLivePhoto: Bark, BookPlayer
- constant CKAccountChangedNotification: Dime, NetNewsWire
- constant CKCurrentUserDefaultName: Clipbara, NetNewsWire
- constant CKPartialErrorsByItemIDKey: Dime, NetNewsWire
- constant NSInvalidatedAllObjectsKey: OutRun, Wikipedia
- constant NSInvalidatedObjectsKey: OutRun, Wikipedia
- constant NSSQLiteErrorDomain: BookPlayer, Dime
- constant UIActivityTypePostToFlickr: CardDecks, Wikipedia
- constant UIActivityTypePostToTencentWeibo: CardDecks, Wikipedia
- constant UIFontFeatureSelectorIdentifierKey_ForNewSwiftAPI: NetNewsWire, PocketCasts
- constant UIFontFeatureTypeIdentifierKey_ForNewSwiftAPI: NetNewsWire, PocketCasts
- function (extension in UIKit):__C.UIKeyCommand.init(title: Swift.String, image: Swift.Optional&lt;__C.UIImage>, action: ObjectiveC.Selector, input: Swift.String, modifierFlags: __C.UIKeyModifierFlags, p…: NetNewsWire, PocketCasts
- +[NSOrderedSet orderedSetWithOrderedSet:range:copyItems:]: PocketCasts
- +[UIImage systemImageNamed:]: no drawing for "building.columns.fill": Inpenso
- +[UIImage systemImageNamed:]: no drawing for "chart.bar.xaxis": Aidoku
- +[UIImage systemImageNamed:]: no drawing for "cross.case.fill": Inpenso
- +[UIImage systemImageNamed:]: no drawing for "dot.square": HexaCalc
- +[UIImage systemImageNamed:]: no drawing for "equal.circle": Inpenso
- +[UIImage systemImageNamed:]: no drawing for "exclamationmark.3": ToDos
- +[UIImage systemImageNamed:]: no drawing for "gearshape.2.fill": Aidoku
- +[UIImage systemImageNamed:]: no drawing for "iphone.gen3": Inpenso
- +[UIImage systemImageNamed:]: no drawing for "iphone.sizes": OutRun
- +[UIImage systemImageNamed:]: no drawing for "list.bullet.rectangle.portrait": ToDos
- +[UIImage systemImageNamed:]: no drawing for "list.bullet.rectangle.portrait.fill": Inpenso
- +[UIImage systemImageNamed:]: no drawing for "location.app.fill": OutRun
- +[UIImage systemImageNamed:]: no drawing for "receipt": MrTip
- +[UIImage systemImageNamed:]: no drawing for "sparkle": MrTip
- +[UIImage systemImageNamed:]: no drawing for "tablecells": Inpenso
- +[UIImage systemImageNamed:]: no drawing for "wallet.pass.fill": Inpenso
- -[NSConcreteAttributedString addAttribute:value:range:]: FSNotes
- -[SKPaymentQueue setDelegate:]: BookPlayer
- -[WKWebView setInteractionState:]: Kiwix
- Accessibility in Swift, for Kiwix: Accessibility.AccessibilityNotification.Announcement : Accessibility._AccessibilityNotifications in Accessibility: Kiwix
- AppIntents in Swift, for BookPlayer.debug.dylib: (extension in AppIntents):AppIntents.IntentParameter&lt; where A.ValueType == Foundation.Measurement&lt;__C.NSUnitDuration>>.Duration; Foundation.Measuremen…: BookPlayer
- AppIntents in Swift, for FSNotes iOS.debug.dylib: AppIntents.OpenIntent: FSNotes
- AppIntents in Swift, for FSNotes iOS.debug.dylib: AppIntents.OpenIntent; AppIntents.OpenIntent: AppIntents.SystemIntent; AppIntents.OpenIntent.AppIntents.OpenIntent.Value: AppIntents.AppValue; AppInt…: FSNotes
- AppIntents in Swift, for NetNewsWire.debug.dylib: AppIntents.IntentParameterDependency: NetNewsWire
- AppIntents in Swift, for podcasts: (extension in AppIntents):AppIntents.IntentParameter&lt; where A.ValueType == Foundation.Measurement&lt;__C.NSUnitDuration>>.Duration.minutes&lt;A where A: AppIntents._Inten…: PocketCasts
- AppIntents.OpenIntent.AppIntents.OpenIntent.Value: AppIntents.AppValue: FSNotes
- AppIntents.OpenIntent.Value: FSNotes
- AppIntents.OpenIntent.target.getter : A.Value: FSNotes
- AppIntents.OpenIntent.target.modify : A.Value: FSNotes
- AppIntents.OpenIntent.target.setter : A.Value: FSNotes
- AppIntents.OpenIntent: AppIntents.SystemIntent: FSNotes
- AppIntents: updating shortcuts without a system intent service: PocketCasts
- CLLocationManager: the compass (headingAvailable is NO): OpenGpxTracker
- CloudKit in Swift, for Account: Foundation.Data : CloudKit.CKRecordValueProtocol in CloudKit; Foundation.Date : CloudKit.CKRecordValueProtocol in CloudKit; Swift.String : CloudKit.CKRecordValueProtoc…: NetNewsWire
- CloudKit in Swift, for Clipbara: async function pointer to CloudKit.CKSyncEngine.sendChanges(CloudKit.CKSyncEngine.SendChangesOptions) async throws -> (); async function pointer to CloudKit.CKSyncEng…: Clipbara
- Core Data (stores do not load, fetches and saves fail): HexaCalc
- Core Data: NSDerivedAttributeDescription Manga.chapterCount in a compiled model: Aidoku
- Core Data: NSFetchedPropertyDescription Manga.unreadChapters in a compiled model: Aidoku
- Core Data: NSIndexedBySpotlight of Bookmark.title in a compiled model: Kiwix
- Core Data: unreadable or unsupported compiled model: HexaCalc
- CoreML in Swift, for OutRun.debug.dylib: CoreML.MLShapedArray; CoreML.MLShapedArray&lt;A> : CoreML.MLShapedArrayProtocol in CoreML; Swift.Float : CoreML.MLShapedArrayScalar in CoreML; async function poi…: OutRun
- DeveloperToolsSupport in Swift, for BookPlayer.debug.dylib: DeveloperToolsSupport.PreviewRegistry; static DeveloperToolsSupport.PreviewRegistry.fileID.getter : Swift.String; static DeveloperToolsSupp…: BookPlayer
- DeveloperToolsSupport in Swift, for NetNewsWire.debug.dylib: DeveloperToolsSupport.PreviewRegistry; static DeveloperToolsSupport.PreviewRegistry.fileID.getter : Swift.String; static DeveloperToolsSup…: NetNewsWire
- DeveloperToolsSupport in Swift, for OutRun.debug.dylib: DeveloperToolsSupport.PreviewRegistry; static DeveloperToolsSupport.PreviewRegistry.fileID.getter : Swift.String; static DeveloperToolsSupport.…: OutRun
- DeveloperToolsSupport in Swift, for WMF: DeveloperToolsSupport.PreviewRegistry; static DeveloperToolsSupport.PreviewRegistry.fileID.getter : Swift.String; static DeveloperToolsSupport.PreviewRegistry…: Wikipedia
- Foundation in Swift, for OutRun.debug.dylib: (extension in Foundation):Foundation.Measurement&lt;A>&lt; where A: __C.NSDimension>.AttributedStyle : Foundation.FormatStyle in Foundation: OutRun
- MKMapView draws no map (a grid of coordinates with the app's annotations and overlays): OpenGpxTracker
- MediaPlayer: now playing information stays in the app: PocketCasts
- MediaPlayer: remote controls unavailable: PocketCasts
- Network in Swift, for BookPlayer.debug.dylib: Network.NetworkConnection; async function pointer to (extension in Network):Network.NetworkChannel&lt; where A: Network.StreamProtocol>.send&lt;A where A1: Fou…: BookPlayer
- PhotosUI in Swift, for BookPlayer.debug.dylib: PhotosUI.PHPickerViewControllerDelegate; PhotosUI.PHPickerViewControllerDelegate.picker(_: __C.PHPickerViewController, didFinishPicking: Swift.Array&lt;Pho…: BookPlayer
- PhotosUI in Swift, for FSNotes iOS.debug.dylib: PhotosUI.PHPickerViewControllerDelegate: FSNotes
- PhotosUI in Swift, for FSNotes iOS.debug.dylib: PhotosUI.PHPickerViewControllerDelegate; PhotosUI.PHPickerViewControllerDelegate.picker(_: __C.PHPickerViewController, didFinishPicking: Swift.Array&lt;Ph…: FSNotes
- StoreKit in Swift, for Clipbara: StoreKit.AppStore.Platform : Swift.RawRepresentable in StoreKit: Clipbara
- StoreKit in Swift, for podcasts: async function pointer to static StoreKit.AppStore.showManageSubscriptions(in: __C.UIWindowScene, subscriptionGroupID: Swift.String) async throws -> (): PocketCasts
- SwiftData in Swift, for OutRun.debug.dylib: SwiftData.DefaultHistoryTransaction.token : SwiftData.DefaultHistoryToken; SwiftData.DefaultHistoryTransaction.timestamp : Foundation.Date; SwiftData.Histo…: OutRun
- SwiftUI in Swift, for Aidoku: SwiftUI.PropertyList.Element: Aidoku
- SwiftUI in Swift, for Aidoku: SwiftUI.PropertyList.Element; SwiftUI._FlipForRTLEffect; SwiftUI._DelayedPreferenceView; SwiftUI._DelayedPreferenceView&lt;A, B> : SwiftUI.View in SwiftUI: Aidoku
- SwiftUI in Swift, for OutRun.debug.dylib: SwiftUI._EnvironmentBackgroundStyleModifier; SwiftUI._EnvironmentBackgroundStyleModifier&lt;A> : SwiftUI.ViewModifier in SwiftUI: OutRun
- SwiftUI in Swift, for WMF: static SwiftUI.AlignmentID._combineExplicit(childValue: CoreGraphics.CGFloat, _: Swift.Int, into: inout Swift.Optional&lt;CoreGraphics.CGFloat>) -> (): Wikipedia
- SwiftUI in Swift, for dime.debug.dylib: static SwiftUI.GeometryEffect._affectsLayout.getter : Swift.Bool; static SwiftUI.AlignmentID._combineExplicit(childValue: CoreGraphics.CGFloat, _: Swift.Int, i…: Dime
- SwiftUI in Swift, for podcasts: SwiftUI.TextFieldStyle.SwiftUI.TextFieldStyle._Body: SwiftUI.View; SwiftUI.TextFieldStyle._Body; SwiftUI.TextFieldStyle._body(configuration: SwiftUI.TextField&lt;SwiftUI.…: PocketCasts
- SwiftUI the font , which is not there: Habit
- SwiftUI._DelayedPreferenceView: Aidoku
- SwiftUI._DelayedPreferenceView&lt;A, B> : SwiftUI.View in SwiftUI: Aidoku
- SwiftUI._FlipForRTLEffect: Aidoku
- UIActivityViewController: a sheet with the items, Copy and the app's own activities, nothing else to share to: Bark
- UIKit in Swift, for NetNewsWire.debug.dylib: UIKit.UICellConfigurationState.DropState.targeted(UIKit.UICellConfigurationState.DropState.Type) -> UIKit.UICellConfigurationState.DropState: NetNewsWire
- WKWebView: document.getElementsByTagName for a script of the app (there is no page engine): Kiwix
- WidgetKit: reloadAllTimelines without a widget host: Inpenso
- WidgetKit: reloadTimelines without a widget host: FSNotes
- _AppIntents_SwiftUI in Swift, for BookPlayer.debug.dylib: &lt;&lt;opaque return type of (extension in _AppIntents_SwiftUI):SwiftUI.View.shortcutsLinkStyle(_AppIntents_SwiftUI.ShortcutsLinkStyle) -> some>>: BookPlayer
- _MapKit_SwiftUI in Swift, for OutRun.debug.dylib: static _MapKit_SwiftUI.MapContent._makeMapContent(content: SwiftUI._GraphValue&lt;A>, inputs: _MapKit_SwiftUI._MapContentInputs) -> _MapKit_SwiftUI._Map…: OutRun
- class CKAsset: Clipbara
- class CKFetchRecordZoneChangesConfiguration: NetNewsWire
- class CKFetchRecordZoneChangesOperation: NetNewsWire
- class CKModifyRecordsOperation: NetNewsWire
- class CKNotificationInfo: NetNewsWire
- class CKQuery: NetNewsWire
- class CKQueryOperation: NetNewsWire
- class CKRecordZoneNotification: NetNewsWire
- class CKRecordZoneSubscription: NetNewsWire
- class CKReference: NetNewsWire
- class CKSubscription: NetNewsWire
- class INUpcomingMediaManager: BookPlayer
- class MPSeekCommandEvent: BookPlayer
- class OS_dispatch_queue_serial: OutRun
- class SKDownload: Bark
- constant AVMetadataID3MetadataKeyAlbumTitle: BookPlayer
- constant AVMetadataID3MetadataKeyAttachedPicture: PocketCasts
- constant AVMetadataID3MetadataKeyOriginalAlbumTitle: BookPlayer
- constant AVMetadataID3MetadataKeyTitleDescription: PocketCasts
- constant AVMetadataID3MetadataKeyUserURL: PocketCasts
- constant AVMetadataIdentifierID3MetadataBand: BookPlayer
- constant AVMetadataIdentifieriTunesMetadataAlbumArtist: BookPlayer
- constant AVMetadataiTunesMetadataKeyAlbum: BookPlayer
- constant CKErrorRetryAfterKey: NetNewsWire
- constant CKQueryOperationMaximumResults: NetNewsWire
- constant CSQueryContinuationActionType: Wikipedia
- constant CSSearchQueryString: Wikipedia
- constant MPMediaItemPropertyAlbumTrackCount: PocketCasts
- constant MPMediaItemPropertyBookmarkTime: PocketCasts
- constant MPMediaItemPropertyComposer: PocketCasts
- constant MPMediaItemPropertyDiscCount: PocketCasts
- constant MPMediaItemPropertyDiscNumber: PocketCasts
- constant MPMediaItemPropertyGenre: PocketCasts
- constant MPMediaItemPropertyMediaType: PocketCasts
- constant MPMediaItemPropertyPodcastTitle: PocketCasts
- constant NSAddedPersistentStoresKey: OutRun
- constant NSBinaryStoreInsecureDecodingCompatibilityOption: OutRun
- constant NSPersistentStoreCoordinatorStoresDidChangeNotification: OutRun
- constant NSPersistentStoreCoordinatorStoresWillChangeNotification: OutRun
- constant NSRemovedPersistentStoresKey: OutRun
- constant NSURLFileProtectionNone: BookPlayer
- constant UIActivityTypePostToVimeo: CardDecks
- constant UIActivityTypePostToWeibo: Wikipedia
- constant _nw_parameters_configure_protocol_default_configuration: PocketCasts
- constant _nw_parameters_configure_protocol_disable: PocketCasts
- constant kCFLocaleUsesMetricSystem: Wikipedia
- constant kCGImagePropertyExifDateTimeOriginal: GoMap
- constant kCGImagePropertyGPSAltitude: GoMap
- constant kCGImagePropertyGPSAltitudeRef: GoMap
- constant kCGImagePropertyGPSDateStamp: GoMap
- constant kCGImagePropertyGPSImgDirection: GoMap
- constant kCGImagePropertyGPSImgDirectionRef: GoMap
- constant kCGImagePropertyGPSLatitude: GoMap
- constant kCGImagePropertyGPSLatitudeRef: GoMap
- constant kCGImagePropertyGPSLongitude: GoMap
- constant kCGImagePropertyGPSLongitudeRef: GoMap
- constant kCGImagePropertyGPSTimeStamp: GoMap
- function (extension in Foundation):__C.NSUnitMass.init(forLocale: Foundation.Locale, usage: Foundation.MeasurementFormatUnitUsage&lt;__C.NSUnitMass>) -> __C.NSUnitMass: OutRun
- function (extension in UIKit):__C.UIViewController.registerForTraitChanges&lt;A where A: __C.UITraitEnvironment>(_: Swift.Array&lt;UIKit.UITraitDefinition.Type>, handler: (A, __C.UITraitCollection) -> ()) …: Wikipedia
- function CFPreferencesRemoveSuitePreferencesFromApp: PocketCasts
- function __atomic_load: Aidoku
- function _os_log_create: Aidoku
- function _os_log_internal: Aidoku
- function dispatch thunk of WidgetKit.WidgetCenter.getCurrentConfigurations((Swift.Result&lt;Swift.Array&lt;WidgetKit.WidgetInfo>, Swift.Error>) -> ()) -> (): PocketCasts
- function mach_msg: Dime
- function mach_port_allocate: Dime
- function mach_port_insert_right: Dime
- function pthread_from_mach_thread_np: Dime
- function task_get_exception_ports: Dime
- function task_set_exception_ports: Dime
- function thread_get_state: Dime
- function thread_resume: Dime
- function thread_suspend: Dime
- function timespec_get: Kiwix
- function type metadata accessor for CloudKit.CKSyncEngine.State.Serialization: Clipbara
- libswiftAVFoundation.dylib in Swift, for BookPlayerKit: async function pointer to (extension in AVFoundation):__C.AVAsset.loadChapterMetadataGroups(withTitleLocale: Foundation.Locale, containingItems…: BookPlayer
- libswiftDispatch.dylib in Swift, for OutRun.debug.dylib: (extension in Dispatch):__C.OS_dispatch_queue_serial.Attributes; (extension in Dispatch):__C.OS_dispatch_queue_serial.Attributes : Swift.SetAl…: OutRun
- libswiftFoundation.dylib in Swift, for dime.debug.dylib: Foundation.AttributedString.InterpolationOptions; Foundation.AttributedString.InterpolationOptions : Swift.SetAlgebra in Foundation: Dime
- libswiftPhotosUI.dylib in Swift, for Aidoku: PhotosUI.PHPickerViewControllerDelegate: Aidoku
- libswiftPhotosUI.dylib in Swift, for Aidoku: PhotosUI.PHPickerViewControllerDelegate; PhotosUI.PHPickerViewControllerDelegate.picker(_: __C.PHPickerViewController, didFinishPicking: Swift.Array&lt;Photo…: Aidoku
- libswiftPhotosUI.dylib in Swift, for dime.debug.dylib: PhotosUI.PHPickerViewControllerDelegate; PhotosUI.PHPickerViewControllerDelegate.picker(_: __C.PHPickerViewController, didFinishPicking: Swift.A…: Dime
- web pages (the plugin "web" is not there: PLUGINS.md): FSNotes

## What is not tested

- Only what the tasks say. Nobody compares the pictures: a screen that looks wrong and can be used passes.
- Apps that need an account, a payment or a server are not in here, and nothing here has a network.
- System prompts (notifications, photos, location): the permissions are given before the launch on both.
- iPads, landscape, other languages than English, dark mode, widgets, extensions and watch apps.
- Real devices. Apple's side is the iOS Simulator; the build for the device runs on Linux only.
- The Linux results are from arm64 machines. x86_64, where the runner is emulated, is not in them.
- The apps were chosen because they can be tested this way, so the share says nothing about all apps of the App Store.

## Runs

- Apple's simulator: 2027-01-01, [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228), iOS 26.2, apksim-iPhone 17, macOS 15.8.3, Xcode 16.4 Build version 16F6: CardDecks, HexaCalc, MrTip
- Apple's simulator: 2027-01-01, [run 53164895363](https://github.com/aglose/apksim-ios-lab/actions/runs/53164895363), iOS 26.2, apksim-iPhone 17, macOS 15.8.3, Xcode 16.4 Build version 16F6: AfterFees, Aidoku, Bark, BookPlayer, Calculator, Clipbara, FSNotes, Habit, NetNewsWire, SyncUps
- Apple's simulator: 2027-01-01, [run 53169276724](https://github.com/aglose/apksim-ios-lab/actions/runs/53169276724), iOS 26.2, apksim-iPhone 17, macOS 15.8.3, Xcode 16.4 Build version 16F6: GoMap, Inpenso, Kiwix, NumberTileGame, OpenGpxTracker, OutRun, PocketCasts, ToDos, Wikipedia
- Apple's simulator: 2027-01-01, [run 53173810465](https://github.com/aglose/apksim-ios-lab/actions/runs/53173810465), iOS 26.2, apksim-iPhone 17, macOS 15.8.3, Xcode 16.4 Build version 16F6: Dime
- Linux: 2027-01-01, [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228), runner image of [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228): CardDecks, HexaCalc, MrTip
- Linux: 2027-01-01, [run 53164895363](https://github.com/aglose/apksim-ios-lab/actions/runs/53164895363), runner image of [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228): AfterFees, Aidoku, Bark, BookPlayer, Calculator, Clipbara, FSNotes, Habit, NetNewsWire, SyncUps
- Linux: 2027-01-01, [run 53169276724](https://github.com/aglose/apksim-ios-lab/actions/runs/53169276724), runner image of [run 53164895363](https://github.com/aglose/apksim-ios-lab/actions/runs/53164895363): GoMap, Inpenso, Kiwix, NumberTileGame, OpenGpxTracker, OutRun, PocketCasts, ToDos, Wikipedia
- Linux: 2027-01-01, [run 53173810465](https://github.com/aglose/apksim-ios-lab/actions/runs/53173810465), runner image of [run 53169276724](https://github.com/aglose/apksim-ios-lab/actions/runs/53169276724): Dime
- Linux, build for the device: 2027-01-01, [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228), runner image of [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228): CardDecks, HexaCalc, MrTip
- Linux, build for the device: 2027-01-01, [run 53164895363](https://github.com/aglose/apksim-ios-lab/actions/runs/53164895363), runner image of [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228): AfterFees, Aidoku, Bark, BookPlayer, Calculator, Clipbara, FSNotes, Habit, NetNewsWire, SyncUps
- Linux, build for the device: 2027-01-01, [run 53169276724](https://github.com/aglose/apksim-ios-lab/actions/runs/53169276724), runner image of [run 53164895363](https://github.com/aglose/apksim-ios-lab/actions/runs/53164895363): GoMap, Inpenso, Kiwix, NumberTileGame, OpenGpxTracker, OutRun, PocketCasts, ToDos, Wikipedia
- Linux, build for the device: 2027-01-01, [run 53173810465](https://github.com/aglose/apksim-ios-lab/actions/runs/53173810465), runner image of [run 53169276724](https://github.com/aglose/apksim-ios-lab/actions/runs/53169276724): Dime
- Built with Xcode 16.4, Release: NumberTileGame
- Built with Xcode 26.3, Debug: NetNewsWire, Wikipedia
- Built with Xcode 26.3, Release: AfterFees, Aidoku, Bark, Calculator, CardDecks, Clipbara, FSNotes, GoMap, Habit, HexaCalc, Inpenso, MrTip, OpenGpxTracker, SyncUps, ToDos
- Built with Xcode 27.2, Debug: BookPlayer, OutRun
- Built with Xcode 27.2, Release: Dime, Kiwix, PocketCasts

How to run it, and how to add an app: [realapps](../experimental/ios-linux-macho/realapps/README.md).
