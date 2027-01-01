# Real iOS apps on the Linux runner

<!-- Made by experimental/ios-linux-macho/realapps/report.py from results.json beside it. Change those, not this page. -->

Published open-source iOS apps, built by Xcode from a fixed commit of their own repositories and used as a person would: taps, typing and
swipes, and then a look at whether the thing is there, often after a relaunch. The same file and the same steps run on Apple's iOS Simulator and
on [the Linux runner](../experimental/ios-linux-macho/README.md), which has none of Apple's frameworks.

## Result

**7 of 14 tasks that work on Apple's simulator work on Linux too**, in 3 apps. 1 app does all of its tasks there.

| | Tasks |
|---|---:|
| Work on both | 7 |
| Work on Apple's simulator and fail on Linux | 2 |
| Work on Apple's simulator and are not reached on Linux: the app did not start, or ended or stopped in a task before | 5 |
| Fail on Apple's simulator: a faulty flow or build, which counts neither way | 0 |
| No result from Apple's simulator (no run, no build, or the app did not start there), so not counted | 77 |
| No result from Linux, so not counted | 0 |
| All, in 23 apps | 91 |

The build for a real device (`iphoneos`, unsigned) ran on Linux as well, where it could be made: 7 of 14 such tasks.

A run with a failure is repeated once from a fresh install, on both alike, and the better one counts, the first if they are alike. On Linux 2 apps repeated, 0 of them with the second run counted; on Apple's simulator 1 app repeated, 1 of them with the second run counted. "2nd try" marks the tasks of a second run that counts.

## Apps

| App | Interface | License | Commit | Linux | First frame, Linux / Apple | Peak memory, Linux / Apple |
|---|---|---|---|---|---|---|
| [AfterFees](#afterfees) | SwiftUI | GPL-3.0-only | [108502e4](https://github.com/thatpicoder/AfterFees/tree/108502e4af5150b2f9f5adc2ef74c6c08bf7de4d) | not counted | – / – | – / – |
| [Aidoku](#aidoku) | mixed | GPL-3.0-only | [8aa4334e](https://github.com/Aidoku/Aidoku/tree/8aa4334ef96210ae3409a77c46ca1ad8407ced44) | not counted | – / – | – / – |
| [Bark](#bark) | UIKit | MIT | [6480da4b](https://github.com/Finb/Bark/tree/6480da4b204cafcf0d5bdaf7813f749a68e9a179) | not counted | – / – | – / – |
| [BookPlayer](#bookplayer) | mixed | GPL-3.0-only | [7b3bd3e1](https://github.com/TortugaPower/BookPlayer/tree/7b3bd3e11edfb962b0c2de2729aef34563c292a4) | not counted | – / – | – / – |
| [Calculator](#calculator) | SwiftUI | MIT | [e2a182cf](https://github.com/Shubham0812/Calculator_UI/tree/e2a182cf2d3785579b31502fbdc8a264c71de62b) | not counted | – / – | – / – |
| [CardDecks](#carddecks) | ObjC | MIT | [378584bc](https://github.com/aharren/CardDecks/tree/378584bc0ec11c5045bf64e709aa4c1c63133a30) | 0 of 5 | – / 15 s | – / 290 MB |
| [Clipbara](#clipbara) | SwiftUI | GPL-3.0-only | [9f941e09](https://github.com/mobrava/Clipbara/tree/9f941e099a34e689551dc9efee7fc8c414ca24b2) | not counted | – / – | – / – |
| [Dime](#dime) | SwiftUI | GPL-3.0-only | [1ea91dd9](https://github.com/rafsoh/dimeApp/tree/1ea91dd903c3ff26bb0b62bc68a15716d7e4ea1d) | not counted | – / – | – / – |
| [FSNotes](#fsnotes) | UIKit | MIT | [9ac1c032](https://github.com/glushchenko/fsnotes/tree/9ac1c03266d1db3c6565273dd0437b014b2f4be3) | not counted | – / – | – / – |
| [GoMap](#gomap) | UIKit | ISC | [69b8a83b](https://github.com/bryceco/GoMap/tree/69b8a83b54f541220be616b438ab0da9b3b76343) | not counted | – / – | – / – |
| [Habit](#habit) | SwiftUI | MIT | [457711d5](https://github.com/okmoz/Habit/tree/457711d500bf50626fdbb7260b6a4b00e504c305) | not counted | – / – | – / – |
| [HexaCalc](#hexacalc) | UIKit | MIT | [0c85befa](https://github.com/AnthonyH93/HexaCalc/tree/0c85befa8ff470924eaae18ac712fa0194bd0ade) | 2 of 4 | 65 ms / 17 s | 86 MB / 268 MB |
| [Inpenso](#inpenso) | SwiftUI | MIT | [cffe086a](https://github.com/VintusS/Inpenso/tree/cffe086a49c085abe8b0081990205033b96e1306) | not counted | – / – | – / – |
| [Kiwix](#kiwix) | mixed | GPL-3.0-or-later | [32b4d877](https://github.com/kiwix/kiwix-apple/tree/32b4d877335705bf8e32640799dbce914698bc14) | not counted | – / – | – / – |
| [MrTip](#mrtip) | SwiftUI | MIT | [9abfb38c](https://github.com/csprasad/Mr-Tip/tree/9abfb38c122b0fb60730001ec3de5b667bebf4c8) | 5 of 5 | 127 ms / 13 s | 114 MB / 324 MB |
| [NetNewsWire](#netnewswire) | mixed | MIT | [e8146d3b](https://github.com/Ranchero-Software/NetNewsWire/tree/e8146d3bb3fc5b5931c5cc7958270abc081bbff6) | not counted | – / – | – / – |
| [NumberTileGame](#numbertilegame) | ObjC | MIT | [7c0840a0](https://github.com/austinzheng/iOS-2048/tree/7c0840a0f7bd77b01d6a36778a253f8f4b2e6529) | not counted | – / – | – / – |
| [OpenGpxTracker](#opengpxtracker) | UIKit | GPL-3.0-or-later | [cd0954ff](https://github.com/merlos/iOS-Open-GPX-Tracker/tree/cd0954ffcd5ae688b76f8b796607c98ea5c6a0eb) | not counted | – / – | – / – |
| [OutRun](#outrun) | SwiftUI | GPL-3.0-or-later | [c49cecf4](https://github.com/timfraedrich/OutRun/tree/c49cecf4bd9e297c18adfee27f95803e294c1d55) | not counted | – / – | – / – |
| [PocketCasts](#pocketcasts) | mixed | MPL-2.0 | [b988672d](https://github.com/Automattic/pocket-casts-ios/tree/b988672d770111fcc410a5eca9a7cd441662d107) | not counted | – / – | – / – |
| [SyncUps](#syncups) | SwiftUI | MIT | [170bc1ad](https://github.com/pointfreeco/syncups/tree/170bc1ad7b0ec1e64606d7c45c54456a0f26b04c) | not counted | – / – | – / – |
| [ToDos](#todos) | SwiftUI | MIT | [73ffb1aa](https://github.com/SwiftieDev/SwiftUI-ToDos-App/tree/73ffb1aa7f865f8851771a2742ea80d1954e049e) | not counted | – / – | – / – |
| [Wikipedia](#wikipedia) | mixed | MIT | [b80afc16](https://github.com/wikimedia/wikipedia-ios/tree/b80afc16bb52253fb453d4424fbbcc396ec69433) | not counted | – / – | – / – |

The times and sizes are no race. Apple's time is from `simctl launch` to the first window on a hosted Mac, for the first app of each Mac soon after the
simulator's boot: most of it is that Mac, and it says nothing of an iPhone or of a simulator at rest. "Launched twice" means that `simctl` gave no answer
for two minutes and was asked again, which leaves no time worth giving. Apple's memory is without the simulator's own processes; on Linux the one process
has the frameworks in it. Each is the figure of one run, and an app of which no task worked has none.

## Tasks

### AfterFees

| Task | Apple's simulator | Linux |
|---|---|---|
| `estimate`: Estimate proceeds on a hundred dollar sale. | not run | not run |
| `shipping`: Include ten dollars of shipping in the payout estimate. | not run | not run |
| `promote`: Price a promoted listing at the default five percent rate. | not run | not run |

### Aidoku

| Task | Apple's simulator | Linux |
|---|---|---|
| `category`: Give the empty library a reading category. | not run | not run |
| `rename`: Rename the category from its context menu. | not run | not run |
| `restore`: Reopen library preferences to check the saved category. | not run | not run |
| `delete`: Delete the category without fetching any titles. | not run | not run |

### Bark

| Task | Apple's simulator | Linux |
|---|---|---|
| `archive`: Turn off automatic message archiving. | not run | not run |
| `restore`: Check the stored preference and turn archiving back on. | not run | not run |
| `backup`: Open the share sheet for the local message history export. | not run | not run |

### BookPlayer

| Task | Apple's simulator | Linux |
|---|---|---|
| `folder`: Create an audiobook folder in the empty library. | not run | not run |
| `series`: Organize a series in a nested folder. | not run | not run |
| `restore`: Navigate back into the saved series after a relaunch. | not run | not run |
| `import`: Inspect the available import options in the series folder. | not run | not run |

### Calculator

| Task | Apple's simulator | Linux |
|---|---|---|
| `multiply`: Calculate the number of items in three dozen. | not run | not run |
| `subtract`: Subtract a discount from the previous result. | not run | not run |
| `correct`: Clear the display and replace an incorrect operation before evaluating. | not run | not run |
| `negative`: Negate the result and check the signed display. | not run | not run |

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

| Task | Apple's simulator | Linux |
|---|---|---|
| `organize`: Skip optional setup and make a pinboard for the year. | not run | not run |
| `rename`: Rename the board using its row menu. | not run | not run |
| `restore`: Reopen the pinboard chooser after relaunch. | not run | not run |
| `delete`: Confirm removal of the pinboard. | not run | not run |

### Dime

| Task | Apple's simulator | Linux |
|---|---|---|
| `account`: Create a separate local spending account during setup. | not run | not run |
| `categories`: Check Food in the starter categories and skip the reminder prompt. | not run | not run |
| `expense`: Log a $125 expense and find its amount and receipt number in the log. | not run | not run |
| `rename`: Rename the spending account in settings. | not run | not run |
| `restore`: Check the expense and renamed ledger after relaunch. | not run | not run |

### FSNotes

| Task | Apple's simulator | Linux |
|---|---|---|
| `create`: Create a Markdown note by submitting the search field. | not run | not run |
| `search`: Search by part of the title after relaunching. | not run | not run |
| `pin`: Pin the result and verify its changed menu command. | not run | not run |
| `remove`: Trash the pinned note and check that search no longer finds it. | not run | not run |

### GoMap

| Task | Apple's simulator | Linux |
|---|---|---|
| `presets`: Choose French for OpenStreetMap presets only. | not run | not run |
| `restore`: Verify that the preset override survives a relaunch. | not run | not run |
| `automatic`: Restore the system language for map editing. | not run | not run |

### Habit

| Task | Apple's simulator | Linux |
|---|---|---|
| `create`: Create a habit named 10000 for a step goal. | not run | not run |
| `review`: Inspect the daily schedule and completion history. | not run | not run |
| `edit`: Rename the habit to 12000 and check it after restarting. | not run | not run |
| `delete`: Remove the habit and verify the change after relaunch. | not run | not run |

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

| Task | Apple's simulator | Linux |
|---|---|---|
| `wallet`: Create a bank wallet for the year. | not run | not run |
| `rename`: Rename the wallet for the following year. | not run | not run |
| `category`: Add a custom spending category for a future year. | not run | not run |
| `restore`: Verify both customizations in their respective lists. | not run | not run |

### Kiwix

| Task | Apple's simulator | Linux |
|---|---|---|
| `downloads`: Check pending archive downloads from the initial catalogue. | not run | not run |
| `theme`: Choose a dark reading theme. | not run | not run |
| `restore`: Check the theme in a new reader session. | not run | not run |
| `bookmarks`: Check saved pages independently of the catalogue. | not run | not run |

### MrTip

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `calculate`: A bill of 80.00 with the tip of 18 % that is set comes to 94.40, for two people 47.20 each; 20 % makes it 48.00 each | yes | yes | yes |
| `save`: Saves the bill, which is in the list of past bills, also after a relaunch | yes | yes | yes |
| `details`: Opens the saved bill: subtotal, tip and share are those of the calculation | yes | yes | yes |
| `currency`: Changes the currency to euros, which is kept over a relaunch | yes | yes | yes |
| `delete`: Deletes the bill after a question; the list is empty, also after a relaunch | yes | yes | yes |

### NetNewsWire

| Task | Apple's simulator | Linux |
|---|---|---|
| `folder`: Make a folder for feeds on the local account. | not run | not run |
| `rename`: Rename the folder from its context menu. | not run | not run |
| `restore`: Verify the new name after restarting the reader. | not run | not run |
| `delete`: Delete the empty feed folder. | not run | not run |

### NumberTileGame

| Task | Apple's simulator | Linux |
|---|---|---|
| `play`: Start a game with two tiles and a zero score. | not run | not run |
| `merge`: Swipe until two matching tiles merge and score points. | not run | not run |
| `new-game`: Start over after quitting and check that the old score is gone. | not run | not run |

### OpenGpxTracker

| Task | Apple's simulator | Linux |
|---|---|---|
| `record`: Start a GPS logging session, then pause it. | not run | not run |
| `resume`: Resume the paused session and reopen the save dialog. | not run | not run |
| `save`: Save a named GPX and check its suggested name when saving again. | not run | not run |
| `reset`: Cancel the second save and discard the active session. | not run | not run |

### OutRun

| Task | Apple's simulator | Linux |
|---|---|---|
| `profile`: Set up a named local profile and skip Health import. | not run | not run |
| `units`: Verify metric distance and speed in the workout settings. | not run | not run |
| `edit`: Change the display name in the saved profile. | not run | not run |
| `restore`: Verify the local profile after leaving the app. | not run | not run |

### PocketCasts

| Task | Apple's simulator | Linux |
|---|---|---|
| `guest`: Decline interests and reopen as a guest from the offline recommendations screen. | not run | not run |
| `archive`: Keep played episodes for a day. | not run | not run |
| `starred`: Include starred episodes in the archive rule. | not run | not run |
| `restore`: Check both archive settings after relaunch. | not run | not run |

### SyncUps

| Task | Apple's simulator | Linux |
|---|---|---|
| `create`: Create a meeting with a month as its title and two participant IDs. | not run | not run |
| `edit`: Rename the meeting without losing either attendee. | not run | not run |
| `restore`: Reopen the saved meeting and verify both participant IDs. | not run | not run |
| `delete`: Confirm deletion and check that the meeting stays gone. | not run | not run |

### ToDos

| Task | Apple's simulator | Linux |
|---|---|---|
| `create`: Create a reminder list from the empty state. | not run | not run |
| `second`: Add a second list and open its reminder editor. | not run | not run |
| `restore`: Check that both lists survive a relaunch. | not run | not run |
| `reminder`: Add a reminder and check the saved count in its list after relaunch. | not run | not run |

### Wikipedia

| Task | Apple's simulator | Linux |
|---|---|---|
| `languages`: Review the initial language selected for en_US. | not run | not run |
| `add`: Find and add French to the preferred Wikipedias. | not run | not run |
| `finish`: Skip analytics and check the empty saved library. | not run | not run |
| `restore`: Verify French in My languages after relaunch. | not run | not run |

## Known gaps

What the Linux runner itself wrote down as missing while these apps ran (`gaps`), whether or not a task failed by it:

- +[UIImage systemImageNamed:]: no drawing for "dot.square": HexaCalc
- +[UIImage systemImageNamed:]: no drawing for "receipt": MrTip
- +[UIImage systemImageNamed:]: no drawing for "sparkle": MrTip
- Core Data (stores do not load, fetches and saves fail): HexaCalc
- Core Data: unreadable or unsupported compiled model: HexaCalc
- constant UIActivityTypePostToFlickr: CardDecks
- constant UIActivityTypePostToTencentWeibo: CardDecks
- constant UIActivityTypePostToVimeo: CardDecks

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
- Linux: 2027-01-01, [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228), runner image of [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228): CardDecks, HexaCalc, MrTip
- Linux, build for the device: 2027-01-01, [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228), runner image of [run 53158466228](https://github.com/aglose/apksim-ios-lab/actions/runs/53158466228): CardDecks, HexaCalc, MrTip
- Built with Xcode 26.3, Release: CardDecks, HexaCalc, MrTip

How to run it, and how to add an app: [realapps](../experimental/ios-linux-macho/realapps/README.md).
