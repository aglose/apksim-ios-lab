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
| `with app.task(id, go_on=False):` | one task of `app.json`. The first failure ends the flow, and the tasks after it count as not reached. With `go_on=True` the flow goes on after a failure: only when the next task does not need this one, and begin that one with `relaunch()` |
| **Assertions** | a task has to end in one of these |
| `app.wait_text(what, seconds=10)` | it is on the screen, or comes within that time |
| `app.no_text(what, seconds=10)` | it is not on the screen, or goes, and does not come back at once |
| `app.expect(condition, "what was expected")` | |
| `app.above(first, second)` | the order of two rows |
| **Touches** | each waits for what it touches, and until the screen is still afterwards |
| `app.tap(what, nth=0, seconds=10)` | of several, controls come before texts and titles; `nth=-1` is the last one |
| `app.toggle(what)` | the switch of that row, and waits until it has changed |
| `app.long_press(what, nth=0, ms=1000)` | |
| `app.swipe("up"\|"down"\|"left"\|"right", on=None, full=False)` | the screen; with `on` a row to the left or right until its actions show, `full` all the way. `up` moves the finger up and shows what is below |
| `app.scroll_to(what, direction="up", tries=12)` | |
| `app.back()` | the back button of the navigation bar, whatever it is called |
| **Typing** | on a hardware keyboard. Type words with their capitals, and nothing that autocorrection would change |
| `app.type(text, into=None)` | `into`: the field to tap first |
| `app.replace(field, text)` | over all that the field has |
| `app.key("ENTER", times=1)` | also `DEL`, `TAB`, `ESCAPE`, `SPACE` |
| **Looking** | these do not wait, and are no assertion by themselves: put them in `expect` |
| `app.has(what)`, `app.count(what)`, `app.texts()`, `app.is_on(what)` | `count`: places, a button and the text in it being one |
| **The app** | |
| `app.relaunch()` | goes to the home screen, ends the app and starts it again with the same data |
| `app.shot("name")` | keeps a picture. Each task leaves one at its end anyway |
| `app.settle()` | waits until the screen stands still, at most 6 s |

A system prompt (notifications, tracking) is not the app's window, and a flow cannot answer it on Apple's simulator: choose tasks that do not meet one.
