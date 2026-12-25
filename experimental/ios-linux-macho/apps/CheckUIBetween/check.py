"""What goes wrong between two things that work alone: each page is opened by its name."""
import re
import time

GAPS = {"UIActivityViewController: a sheet with the items, Copy and the app's own activities, nothing else to share to"}


def page(app, name):
    app.cmd("open checkuibetween://" + name)
    app.settle()


def delegates(app):
    page(app, "Delegates")
    app.wait_text("app 0 view 0 scene active")
    app.tap_text("Token")
    app.wait_text("app 1 view 1 scene active")
    app.tap_text("Scene")
    app.wait_text("app 1 view 1 scene touched")


def chores(app):
    page(app, "Chores")
    app.wait_text("own wash false")
    app.wait_text("kit wash false")
    app.tap_text("Finish")
    app.wait_text("own wash true")
    app.wait_text("kit wash true")
    app.tap_text("Name it")
    app.wait_text("own dry true")
    app.wait_text("kit dry true")


def drawings(app):
    page(app, "Drawings")
    scale = float(re.search(r"@([\d.]+)x", app.cmd("display"))[1])

    def look(rows):
        app.settle()
        for name, (first, last) in rows.items():
            a, b, c, d = app.find(name).rect
            got = [app.pixel(a + (110 + x) * scale, (b + d) / 2)[1] < 120 for x in (10, 70)]
            app.expect(got == [first, last], f"red at the left and the right of {name}: {got}")

    look({"canvas": (True, False), "shape": (True, False), "clip": (True, False), "slid": (True, False), "visual": (True, False)})
    app.tap_text("Fill up")
    look({"canvas": (True, True), "shape": (True, True), "clip": (True, True), "visual": (False, True)})
    a, b, c, d = app.find("slid").rect
    app.expect(app.pixel(a + 165 * scale, (b + d) / 2)[1] < 120, "the effect moved it by 20")
    a, b, c, d = app.find("ring").rect
    middle = a + 150 * scale, (b + d) / 2
    app.expect(app.pixel(*middle)[1] < 120, "the ring is full")
    app.tap_text("Hollow")
    app.expect(app.pixel(*middle)[1] > 240, "the ring is hollow")
    app.tap_text("Hollow")
    app.expect(app.pixel(*middle)[1] < 120, "the ring is full again")


def numbers(app):
    page(app, "Numbers")
    app.tap_text("1")
    app.cmd("key DEL")
    app.type("42")
    app.wait_text("n 1 saved none")
    app.cmd("key ENTER")
    app.wait_text("n 42 saved commit 42 submit 42")


def barred(app):
    page(app, "Barred")
    app.tap_text("Kit field")
    app.wait_text("Formats")
    app.tap_text("With keys")
    app.tap_text("Our field")
    app.wait_text("Ours")
    app.no_text("Formats")
    app.tap_text("Kit field")
    app.wait_text("Formats")


def row_sheet(app):
    page(app, "RowSheet")
    app.tap_text("Open one")
    app.tap_text("Delete one")
    app.wait_text("Deleted")
    app.tap_text("Good")
    app.no_text("Open one")
    app.tap_text("Open two")
    app.wait_text("Delete two")
    app.tap_text("Delete two")
    app.tap_text("Good")


def shared(app):
    page(app, "Shared")
    app.tap_text("Share it")
    app.wait_text("shared words")
    time.sleep(2)
    app.tap_text("Close")
    app.wait_text("While it was shared")
    app.tap_text("Good")


def kept(app):
    page(app, "Kept")
    for i in range(3):
        app.tap_text("Open")
        app.wait_text("low thing")
        app.tap_text("Close")
        app.no_text("low thing")
    app.wait_for("the objects of the closed sheets to end", lambda: len([s for s in app.log if s.strip() == "a thing ended"]) >= 3)


def swiped(app):
    page(app, "Swiped")
    count = lambda: len([s for s in app.log if s.strip() == "first appears"])
    app.wait_for("the first page", lambda: count() == 1)
    app.tap_text("Further")
    app.wait_text("the detail")
    w, h = app.pixels()[:2]
    app.cmd(f"touch down 4 {h // 2}")
    for x in (40, 80, 120, 80, 40, 10):
        app.cmd(f"touch move {x} {h // 2}")
        time.sleep(0.1)
    app.cmd(f"touch up 10 {h // 2}")
    app.settle()
    app.wait_text("the detail")
    app.expect(not app.find("Further"), "the swipe was let go")
    n = count()
    app.cmd("back")
    app.settle()
    app.wait_text("Further")
    app.wait_for("the first page to appear again", lambda: count() == n + 1)


def heads(app):
    page(app, "Heads")

    def look(name):
        app.settle()
        a, b, c, d = app.wait_text(name).rect
        return a, d - b, app.pixel(a - 6, (b + d) / 2)

    app.tap_text("Again 0")
    app.wait_text("new 0")
    app.tap_text("Again 1")
    app.no_text("new 0")
    one, two = look("Head one"), look("Head two")
    app.expect(one == two, f"a header without rows is one all the same: {one}, {two}")


def converted(app):
    page(app, "Converted")
    a, b, c, d = app.wait_text("target").rect
    app.tap((a + c) // 2, (b + d) // 2)
    app.wait_text(re.compile(r"^tapped at (99|100|101) (49|50|51)$"))


def check(app):
    app.wait_text("page none")
    for f in (delegates, chores, drawings, numbers, barred, row_sheet, shared, kept, swiped, heads, converted):
        f(app)
