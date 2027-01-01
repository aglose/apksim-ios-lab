# Real iOS apps on the Linux runner

<!-- Made by experimental/ios-linux-macho/realapps/report.py from results.json beside it. Change those, not this page. -->

Published open-source iOS apps, built by Xcode from a fixed commit of their own repositories and used as a person would: taps, typing and
swipes, and then a look at whether the thing is there, often after a relaunch. The same file and the same steps run on Apple's iOS Simulator and
on [the Linux runner](../experimental/ios-linux-macho/README.md), which has none of Apple's frameworks.

## Result

There is no task yet with a result from both.

| | Tasks |
|---|---:|
| Work on both | 0 |
| Work on Apple's simulator and not on Linux | 0 |
| Fail on Apple's simulator: a faulty flow or build, which counts neither way | 0 |
| No result from Apple's simulator (no run, no build, or the app did not start there), so not counted | 14 |
| No result from Linux, so not counted | 0 |
| All, in 3 apps | 14 |

A run with a failure is repeated once from a fresh install, on both alike, and the better one counts. "2nd try" marks the tasks of such a run: 0 apps on Linux, 0 on Apple's simulator.

## Apps

| App | Interface | License | Commit | Linux | First frame, Linux / Apple | Peak memory, Linux / Apple |
|---|---|---|---|---|---|---|
| [CardDecks](#carddecks) | ObjC | MIT | [378584bc](https://github.com/aharren/CardDecks/tree/378584bc0ec11c5045bf64e709aa4c1c63133a30) | not counted | – / – | – / – |
| [HexaCalc](#hexacalc) | UIKit | MIT | [0c85befa](https://github.com/AnthonyH93/HexaCalc/tree/0c85befa8ff470924eaae18ac712fa0194bd0ade) | not counted | – / – | – / – |
| [MrTip](#mrtip) | SwiftUI | MIT | [9abfb38c](https://github.com/csprasad/Mr-Tip/tree/9abfb38c122b0fb60730001ec3de5b667bebf4c8) | not counted | – / – | – / – |

The times and sizes are no race. Apple's time is from `simctl launch` to the first window, in a simulator that has just booted on a hosted Mac: most of it is that
Mac, and it says nothing of an iPhone or of a simulator at rest. Its simulator's own processes are not in the
memory; on Linux the one process has the frameworks in it. Each is the figure of one run.

## Tasks

### CardDecks

| Task | Apple's simulator | Linux |
|---|---|---|
| `decks`: Closes the release notes of the first start; the decks that come with the app are in the list | not run | not run |
| `add-deck`: Adds a deck, which is at the end of the list without cards, also after a relaunch | not run | not run |
| `add-card`: Adds a card to that deck and writes a text on it, which is in the deck's list | not run | not run |
| `show-card`: The deck shows its card with that text, also after a relaunch | not run | not run |
| `delete-deck`: Deletes the deck by a swipe over its row; it is gone, also after a relaunch, and the others are still there | not run | not run |

### HexaCalc

| Task | Apple's simulator | Linux |
|---|---|---|
| `calculate`: Adds 10 and 32 in hexadecimal: 42 | not run | not run |
| `convert`: The result is there on the other tabs, in binary and as 66 in decimal | not run | not run |
| `history`: The calculation is in the history, also after a relaunch | not run | not run |
| `hide-tab`: Switches the binary tab off in the settings; it is gone, also after a relaunch | not run | not run |

### MrTip

| Task | Apple's simulator | Linux |
|---|---|---|
| `calculate`: A bill of 80.00 with the tip of 18 % that is set comes to 94.40, for two people 47.20 each; 20 % makes it 48.00 each | not run | not run |
| `save`: Saves the bill, which is in the list of past bills, also after a relaunch | not run | not run |
| `details`: Opens the saved bill: subtotal, tip and share are those of the calculation | not run | not run |
| `currency`: Changes the currency to euros, which is kept over a relaunch | not run | not run |
| `delete`: Deletes the bill after a question; the list is empty, also after a relaunch | not run | not run |

## Known gaps

What the Linux runner itself wrote down as missing while these apps ran (`gaps`), whether or not a task failed by it:

- none

## What is not tested

- Only what the tasks say. Nobody compares the pictures: a screen that looks wrong and can be used passes.
- Apps that need an account, a payment or a server are not in here, and nothing here has a network.
- System prompts (notifications, photos, location): the permissions are given before the launch on both.
- iPads, landscape, other languages than English, dark mode, widgets, extensions and watch apps.
- Real devices. Apple's side is the iOS Simulator; the build for the device runs on Linux only.
- The Linux results are from arm64 machines. x86_64, where the runner is emulated, is not in them.
- The apps were chosen because they can be tested this way, so the share says nothing about all apps of the App Store.

## Runs

- Apple's simulator: no run
- Linux: no run
- Linux, build for the device: no run

How to run it, and how to add an app: [realapps](../experimental/ios-linux-macho/realapps/README.md).
