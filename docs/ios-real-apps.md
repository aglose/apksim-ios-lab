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
| Work on Apple's simulator and fail on Linux | 3 |
| Work on Apple's simulator and are not reached on Linux: the app did not start, or ended or stopped in a task before | 4 |
| Fail on Apple's simulator: a faulty flow or build, which counts neither way | 0 |
| No result from Apple's simulator (no run, no build, or the app did not start there), so not counted | 0 |
| No result from Linux, so not counted | 0 |
| All, in 3 apps | 14 |

The build for a real device (`iphoneos`, unsigned) ran on Linux as well, where it could be made: 7 of 14 such tasks.

A run with a failure is repeated once from a fresh install, on both alike, and the better one counts, the first if they are alike. On Linux 2 apps repeated, 0 of them with the second run counted; on Apple's simulator 0 apps repeated, 0 of them with the second run counted. "2nd try" marks the tasks of a second run that counts.

## Apps

| App | Interface | License | Commit | Linux | First frame, Linux / Apple | Peak memory, Linux / Apple |
|---|---|---|---|---|---|---|
| [CardDecks](#carddecks) | ObjC | MIT | [378584bc](https://github.com/aharren/CardDecks/tree/378584bc0ec11c5045bf64e709aa4c1c63133a30) | 0 of 5 | – / 23 s | – / 283 MB |
| [HexaCalc](#hexacalc) | UIKit | MIT | [0c85befa](https://github.com/AnthonyH93/HexaCalc/tree/0c85befa8ff470924eaae18ac712fa0194bd0ade) | 2 of 4 | 65 ms / 180 s | 85 MB / 265 MB |
| [MrTip](#mrtip) | SwiftUI | MIT | [9abfb38c](https://github.com/csprasad/Mr-Tip/tree/9abfb38c122b0fb60730001ec3de5b667bebf4c8) | 5 of 5 | 126 ms / 15 s | 114 MB / 343 MB |

The times and sizes are no race. Apple's time is from `simctl launch` to the first window on a hosted Mac, for the first app of each Mac soon after the
simulator's boot: most of it is that Mac, and it says nothing of an iPhone or of a simulator at rest. "Launched twice" means that `simctl` gave no answer
for two minutes and was asked again, which leaves no time worth giving. Apple's memory is without the simulator's own processes; on Linux the one process
has the frameworks in it. Each is the figure of one run, and an app of which no task worked has none.

## Tasks

### CardDecks

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `decks`: Closes the release notes of the first start; the decks that come with the app are in the list | yes | **no** | **no** |
| `add-deck`: Adds a deck, which is at the end of the list without cards, also after a relaunch | yes | not reached | not reached |
| `add-card`: Adds a card to that deck and writes a text on it, which is in the deck's list | yes | not reached | not reached |
| `show-card`: The deck shows its card with that text, also after a relaunch | yes | not reached | not reached |
| `delete-deck`: Deletes the deck by a swipe over its row; it is gone, also after a relaunch, and the others are still there | yes | not reached | not reached |

- Linux, `decks`: 'Release Notes' did not appear in 10 s
- Linux, build for the device, `decks`: the same

### HexaCalc

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `calculate`: Adds 10 and 32 in hexadecimal: 42 | yes | yes | yes |
| `convert`: The result is there on the other tabs, in binary and as 66 in decimal | yes | yes | yes |
| `history`: The calculation is in the history, also after a relaunch | yes | **no** | **no** |
| `hide-tab`: Switches the binary tab off in the settings; it is gone, also after a relaunch | yes | **no** | **no** |

- Linux, `history`: the app ended (status 134) during `home`: HexaCalc/AppDelegate.swift:149: Fatal error: Unresolved error Error Domain=NSCocoaErrorDomain Code=134080 "No managed object model was found." UserInfo={NSLocalizedDescription=No managed object model was found.}, ["NSLocalizedDescription": No managed object model was found.]
- Linux, `hide-tab`: the app ended (status 134) during `home`: HexaCalc/AppDelegate.swift:149: Fatal error: Unresolved error Error Domain=NSCocoaErrorDomain Code=134080 "No managed object model was found." UserInfo={NSLocalizedDescription=No managed object model was found.}, ["NSLocalizedDescription": No managed object model was found.]
- Linux, build for the device, `history`: the same
- Linux, build for the device, `hide-tab`: the same

### MrTip

| Task | Apple's simulator | Linux | Linux, device build |
|---|---|---|---|
| `calculate`: A bill of 80.00 with the tip of 18 % that is set comes to 94.40, for two people 47.20 each; 20 % makes it 48.00 each | yes | yes | yes |
| `save`: Saves the bill, which is in the list of past bills, also after a relaunch | yes | yes | yes |
| `details`: Opens the saved bill: subtotal, tip and share are those of the calculation | yes | yes | yes |
| `currency`: Changes the currency to euros, which is kept over a relaunch | yes | yes | yes |
| `delete`: Deletes the bill after a question; the list is empty, also after a relaunch | yes | yes | yes |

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

- Apple's simulator: 2027-01-01, not run by the workflow, iOS 26.2, apksim-iPhone 17, macOS 15.8.3, Xcode 16.4 Build version 16F6: CardDecks, HexaCalc, MrTip
- Linux: 2027-01-01, not run by the workflow, runner image of 4a3f290afd252dac6dcd440a0f538dd2d33af5a9: CardDecks, HexaCalc, MrTip
- Linux, build for the device: 2027-01-01, not run by the workflow, runner image of 4a3f290afd252dac6dcd440a0f538dd2d33af5a9: CardDecks, HexaCalc, MrTip
- Built with Xcode 26.3, Release: CardDecks, HexaCalc, MrTip

How to run it, and how to add an app: [realapps](../experimental/ios-linux-macho/realapps/README.md).
