# Real apps, here and on Apple's simulator

Published open-source apps, built by Xcode from a fixed commit of their own repositories, used as a person would: the same flow runs on the Linux
runner and on Apple's simulator (the `coresim` backend, on one of GitHub's Macs). `docs/ios-real-apps.md` has the last results.
Nothing of the apps is in this repository: `apps/<Name>/` says where the source is, how it is built and what is done with it.

## Add an app
`apps/<Name>/app.json`:
```json
{
  "name": "Name", "repo": "https://github.com/OWNER/REPO", "commit": "<full SHA>", "license": "MIT", "ui": "SwiftUI",
  "project": "Name.xcodeproj", "scheme": "Name", "xcode": "26.3", "configuration": "Release", "setup": [],
  "bundle_id": "com.example.name", "network": "none",
  "tasks": [{"id": "add", "what": "adds an item, which is still there after a relaunch"}]
}
```
- `ui`: `SwiftUI`, `UIKit`, `mixed` or `ObjC`. `workspace` in place of `project`. Paths are relative to the app's checkout.
- `xcode`: a version that GitHub's `macos-15` has as `/Applications/Xcode_VERSION.app` (`16.4`, `26.3`).
- `setup`: shell commands in the checkout before the build. They may fetch dependencies or make a project file, not change what the app does.
- `network`: `none` (the app runs without any) or `mock` (reserved: nothing provides a server yet, so such an app is refused).
- Optional: `"xcodebuild": ["NAME=VALUE"]`, more build settings. The app must need no account, no payment and no server.
- `tasks`: all of them, in the order of the flow. A task that fails here stays in the list.

`apps/<Name>/flow.py`:
```python
def flow(app):
    with app.task("add"):
        app.tap("Add")
        app.type("Milk", into="Title")
        app.tap("Save")
        app.wait_text("Milk")
        app.relaunch()
        app.wait_text("Milk")        # a task ends in an assertion about what came of it
```
The flow begins with the app just launched, without data, in English, light, in UTC, all permissions that can be given beforehand given, offline.
It must not ask which runner it is on.

## What `app` has
`what` is the exact text, label, placeholder or identifier of something that is on the screen, or a compiled pattern (`re.compile(r"^3 of")`) that is
searched in them, or a tuple of either, when an icon has one name on one system and another on the other. Of a row that reads `Milk, 2 bottles` each part between `, ` counts as well. Straight and
typographic quotes are the same. What lies under a sheet is still found: ask for something that only the sheet has.

| | |
|---|---|
| `with app.task(id, go_on=False):` | one task of `app.json`. The first failure ends the flow, and the tasks after it count as not reached. With `go_on=True` the flow goes on after a failure: only when the next task does not need this one, and begin that one with `relaunch()`. When the app has ended, nothing goes on |
| **Assertions** | a task has to end in one of these |
| `app.wait_text(what, seconds=10)` | it is on the screen, or comes within that time |
| `app.no_text(what, seconds=10)` | it is not on the screen, or goes, and does not come back at once |
| `app.expect(condition, "what was expected")` | |
| `app.above(first, second)` | the order of two rows |
| **Touches** | each waits for what it touches, and until the screen is still afterwards |
| `app.tap(what, nth=0, seconds=10)` | the middle of it or, when it is a row named for the one control in it, of that control; of several, controls come before texts and titles; `nth=-1` is the last one |
| `app.toggle(what)` | the switch of that row, and waits until it has changed |
| `app.long_press(what, nth=0, ms=1000)` | |
| `app.swipe("up"\|"down"\|"left"\|"right", on=None, full=False)` | the screen; with `on` a row to the left or right until its actions show, `full` all the way. `up` moves the finger up and shows what is below |
| `app.scroll_to(what, direction="up", tries=12)` | |
| `app.back()` | the back button of the navigation bar, whatever it is called |
| **Typing** | on a hardware keyboard. Type words with their capitals, and nothing that autocorrection would change. In a field that writes capitals only, letters come out the other way around on Apple's simulator, and after a letter with accents (`bell`) its list of them can stay open and take the next touch: type digits there |
| `app.type(text, into=None)` | `into`: the field to tap first |
| `app.replace(field, text)` | over all that the field has |
| `app.key("ENTER", times=1)` | also `DEL`, `TAB`, `ESCAPE`, `SPACE` |
| **Places** | an app that names no launch screen is shown small and scaled up by iOS; touches still go where the thing is seen, and less of it fits on the screen: `scroll_to` first |
| **Looking** | these do not wait, and are no assertion by themselves: put them in `expect` |
| `app.has(what)`, `app.count(what)`, `app.texts()`, `app.is_on(what)` | `count`: places, a button and the text in it being one |
| **The app** | |
| `app.relaunch()` | goes to the home screen, ends the app and starts it again with the same data |
| `app.shot("name")` | keeps a picture. Each task leaves one at its end anyway |
| `app.settle()` | waits until the screen stands still, at most 6 s |

A system prompt (notifications, tracking) is not the app's window, and a flow cannot answer it on Apple's simulator: choose tasks that do not meet one.

## Running it
The workflow `real-apps` does all of it, by hand (**Run workflow**, all apps or some by name) or on Saturdays: it builds the apps, uses them on both
runners and makes the page. Its artifact `real-apps-report` has `results.json` and `ios-real-apps.md`; put them into this folder and `docs/` to
keep them. `real-apps-linux-*` and `real-apps-apple-*` have a picture and the `nodes` of the screen at the end of every task, and the log.

One step at a time, here with the builds of the workflow's artifacts `real-apps-builds-*`, unpacked into one `builds/` (each app has its own folder in it), which
need no Mac on Linux:
```bash
python3 build.py --out builds MrTip                                       # a Mac with the Xcode of app.json
docker run --rm --network none -v "$PWD/../../..:/src:ro" -v "$PWD/builds:/builds:ro" -v "$PWD/out:/out" apksim-ios-linux:test \
  python3 /src/experimental/ios-linux-macho/realapps/run.py --runner linux --builds /builds --out /out MrTip
python3 run.py --runner coresim --builds builds --out out-apple MrTip      # a Mac with Xcode: Apple's simulator
python3 report.py --results out out-apple --builds builds                  # results.json and docs/ios-real-apps.md
python3 selftest.py                                                        # the scripts, without an app; one of the quick checks
```

What is counted, and how:
- Both use the same file, the build for the simulator. The build for a device runs on Linux too and is counted apart.
- A task counts only when it passes on Apple's simulator. When it does not, the flow or the build is at fault: it stays in the table, marked, and counts neither way. An app that Apple's simulator did not even start is no result.
- After a failure the whole flow runs once more from a fresh install, on both alike. The better run counts, and the page says that it was the second.
- New results of an app replace all that is known of it. Results of another commit than the one in `app.json` are not used.
- What the app does is no fault of the flow: an app that ends at its launch "did not start", one that ends in a task has failed that one, and the tasks after it are
  not reached, with `go_on` too. Those count against the runner all the same, and the page tells them from the ones that were tried.
- `run.py` ends with 1 only for a faulty flow or a fault of its own. Do not take out or ease a task because it fails on Linux: that is what the page is for.
