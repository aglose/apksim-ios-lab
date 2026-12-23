"""The smaller system frameworks: assertions at launch (main.m), and what needs a finger or a control command."""
import re
import time


def assertions(app, after=0):
    done = app.wait_for("the assertions", lambda: next((s for s in app.log[after:] if s.startswith("DONE")), None), 60)
    failed(app, after)
    app.expect(done.endswith(" 0 failed"), done)


def failed(app, after=0):
    lines = [s for s in app.log[after:] if s.startswith("FAIL")]
    app.expect(not lines, "\n".join(lines))


def order(app, after, *lines):
    """Those lines are in the log since `after`, in that order."""
    def there():
        rest = iter(app.log[after:])
        return all(any(line == got for got in rest) for line in lines)
    app.wait_for("in the log: " + ", ".join(lines), there)


def notifications(app):
    at = len(app.log)
    app.tap_text("Ask")
    app.wait_text("“System” Would Like to Send You Notifications")
    app.shot("1-permission")
    app.tap_text("Allow")
    app.wait_text("granted")
    order(app, at, "app resigns", "app active")
    app.tap_text("Schedule")
    app.wait_text("scheduled")

    app.tap_text("Soon")
    app.wait_text("It is time")
    app.settle()
    app.shot("2-banner")
    app.tap_text("Meeting")
    app.wait_text(re.compile("^default value .*badge 3"))
    app.no_text("It is time")

    # In the background it shows by itself, and a tap opens the app.
    app.tap_text("Soon")
    app.cmd("home")
    at = len(app.log)
    app.wait_text("It is time")
    app.settle()
    app.tap_text("Meeting")
    order(app, at, "app enters", "did receive default", "app active")
    app.expect("will present soon" not in app.log[at:], "the delegate was asked in the background")

    # A long press shows the actions, one of them with text.
    app.tap_text("Soon")
    title = app.wait_text("Meeting")
    app.settle()
    x, y = title.rect[0] + 20, title.rect[1] + 10
    app.cmd(f"tap {x} {y} 800")
    app.settle()
    app.wait_text("Snooze")
    app.shot("3-actions")
    app.tap_text("Reply")
    app.type("on my way")
    app.tap_text("Send")
    app.wait_text(re.compile("^REPLY value on my way"))

    app.tap_text("Miss")
    app.wait_text("leave now")
    app.quit()
    time.sleep(1.5)
    after = len(app.log)
    app.launch()
    assertions(app, after)


def face(app):
    at = len(app.log)
    app.tap_text("Face")
    app.wait_text("asking")
    app.cmd("biometrics match")
    app.wait_text("face matched, type 2")
    order(app, at, "app resigns", "app active")
    app.cmd("biometrics nomatch")  # before its prompt
    app.tap_text("Face")
    app.wait_text("face error -1")
    app.tap_text("Face")
    app.wait_text("asking")
    app.cmd("biometrics cancel")
    app.wait_text("face error -2")
    app.cmd("biometrics unenroll")
    app.tap_text("Face")
    app.wait_text("cannot -7 type 2")
    app.cmd("biometrics enroll")
    app.tap_text("Withdraw")
    app.wait_text("withdrawn 0 -9")
    app.tap_text("Vault")
    app.cmd("biometrics cancel")
    app.wait_text("vault -128 -")
    app.tap_text("Vault")
    app.cmd("biometrics match")
    app.wait_text("vault 0 gold")


def check(app):
    assertions(app)
    face(app)
    notifications(app)
    failed(app)
