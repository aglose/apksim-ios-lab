"""Parlor: a chat. Older messages come above what is read, new ones at the end; the keyboard, reactions, attachments."""
import re

ARGS = ["--locale", "en_US"]


def lines(app):
    """The numbered messages on the screen and where they are."""
    return {int(m[1]): n.rect[1] for n in app.nodes() if (m := re.match(r"(\d+): ", n.text)) and n.rect[3] > 206}


def field(app):
    return next(n for n in app.nodes() if n.role == "EditText")


def reads(app):
    app.wait_text("59: Who has seeds to swap?")
    app.tap_text("Garden Club")
    app.wait_text("Seeds, soil and slugs")
    app.expect(max(lines(app)) == 59, f"not at the end: {lines(app)}")
    app.no_text("Latest")
    for want in (39, 19, 0):
        for _ in range(12):
            if min(lines(app)) <= want:
                break
            app.cmd("swipe 400 500 400 1300")
            app.settle()
        app.expect(min(lines(app)) <= want, f"{want} did not come: {lines(app)}")
    app.wait_text("Latest")
    app.tap_text("Latest")
    app.wait_text("59: Who has seeds to swap?")
    app.no_text("Latest")


def stands(app):
    """What is read does not move when older ones come above it."""
    app.cmd("back")
    app.settle()
    app.tap_text("Book Circle")
    app.wait_text("59: The ending is worth it.")
    app.expect(max(lines(app)) == 59, f"not at the end: {lines(app)}")


def writes(app):
    app.tap_node(field(app))
    before = field(app).rect
    app.expect(before[3] < 1300, f"the field is not above the keyboard: {before}")
    app.wait_text("59: The ending is worth it.")
    app.expect(lines(app)[59] < before[1], "the last message is behind the field")
    app.type("I like the sea")
    app.wait_text("Send")
    app.cmd("tap-text Send")  # without waiting for a still screen: the next line is there for less than a second
    app.wait_text("Iris is typing")
    app.wait_text("I like the sea")
    app.wait_text("You said 4 words.")
    app.no_text("Iris is typing")
    app.expect(app.wait_text("You said 4 words.").rect[3] < field(app).rect[1], "the answer is behind the field")
    app.type("one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen")
    after = field(app).rect
    app.expect(after[3] - after[1] > before[3] - before[1] + 30, f"the field does not grow: {before} {after}")
    app.tap_text("Send")
    app.wait_text("You said 15 words.")


def reacts(app):
    a, b, c, d = app.wait_text("You said 15 words.").rect
    x, y = (a + c) // 2, (b + d) // 2
    app.cmd(f"tap {x} {y}")
    app.cmd(f"tap {x} {y}")
    app.wait_text("👍 1")
    app.settle()
    a, b, c, d = app.wait_text("You said 15 words.").rect
    app.cmd(f"tap {x} {(b + d) // 2} 900")
    app.tap_text("🌱")
    app.wait_text("🌱 1")
    app.settle()


def leaves(app):
    app.cmd("back")
    app.settle()
    app.wait_text("Garden Club")
    app.wait_text("You said 15 words.")  # the last line of the room
    app.tap_text("Garden Club")
    app.tap_node(field(app))
    app.type("Are you there?")
    app.wait_text("Send")
    app.cmd("tap-text Send")  # and out of the room before the answer
    app.cmd("back")
    app.settle()
    app.wait_text("1 unread")
    app.wait_text("Good question.")
    app.tap_text("Garden Club")
    app.wait_text("Good question.")
    app.cmd("back")
    app.settle()
    app.no_text("1 unread")


def check(app):
    for step in (reads, stands, writes, reacts, leaves):
        step(app)
