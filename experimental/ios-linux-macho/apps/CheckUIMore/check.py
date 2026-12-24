"""What the other checks of SwiftUI leave out: each page is opened by its name."""


def page(app, name):
    app.cmd("open checkuimore://" + name)
    app.settle()


def check(app):
    app.wait_text("page none")
    cells(app)
    grid(app)
    fields(app)
    chat(app)
    keyboard(app)
    scopes(app)
    effects(app)
    keys(app)
    phases(app)


def said(app, line):
    app.wait_for(line, lambda: [s for s in app.log if s.strip() == line])


def top(app, text):
    return app.wait_text(text).rect[1]


def height(app, role, text):
    """Of the cell that has the text."""
    r = app.wait_text(text).rect
    return next(n.rect[3] - n.rect[1] for n in app.nodes() if role in n.role and n.rect[1] <= r[1] and n.rect[3] >= r[3])


def cells(app):
    page(app, "Cells")
    said(app, "red true")
    said(app, "half blue true")
    said(app, "by scheme 0.0 1.0")
    app.shot("cells")
    app.expect(abs(height(app, "Cell", "row 0") - 88) <= 4, f"a small row is {height(app, 'Cell', 'row 0')} high, not 44 points")
    app.expect(abs(height(app, "Cell", "tall") - 160) <= 4 and abs(height(app, "Cell", "least") - 140) <= 4, "the heights that the content wants")
    was = top(app, "row 1")
    app.tap_text("row 0")
    app.wait_text("more of 0")
    app.settle()
    app.expect(top(app, "row 1") - was > 150, "a row grows with its content")
    app.tap_text("row 0")
    app.no_text("more of 0")
    app.settle()
    app.expect(top(app, "row 1") == was, "and gets small again")
    app.tap_text("tall")
    said(app, "selected 2")
    app.wait_text("marks 1")


def grid(app):
    page(app, "Grid")
    app.wait_text("row 2")
    app.shot("grid")
    was = top(app, "row 1")
    app.tap_text("row 0")
    app.wait_text("more of 0")
    app.settle()
    app.expect(top(app, "row 1") - was > 150, "a cell grows with its content")


def named(app, identifier):
    return next(n for n in app.nodes() if n.id == identifier)


def fields(app):
    page(app, "Fields")
    app.tap_text("open fields")
    app.wait_text("vertical text")
    app.settle()
    app.shot("fields")
    scale = named(app, "editor").rect[3] - named(app, "editor").rect[1]  # of 60 points
    line = (named(app, "note").rect[3] - named(app, "note").rect[1])
    few = (named(app, "few").rect[3] - named(app, "few").rect[1])
    app.expect(abs(few - 3 * line) < line / 2, f"three lines at least: {few}, one is {line}")
    bordered = named(app, "bordered").rect
    app.expect(bordered[3] - bordered[1] > line * 1.4, f"a field with a border is higher than its line: {bordered}")
    for i in ("note", "empty", "few", "editor"):
        x1, y1, x2, y2 = named(app, i).rect
        app.expect(ink(app, x1, y1, x2, y1 + min(line, y2 - y1)), f"the words of {i} are not where the field is")


def ink(app, x1, y1, x2, y2):
    """Is there anything but the background?"""
    return len(set(app.region(x1, y1, x2, y2))) > 3


def chat(app):
    page(app, "Chat")
    app.tap_text("to end")
    app.wait_text("line 39")
    app.tap_text("to 5")
    app.wait_text("line 5")
    app.settle()
    bar = 60 * app.pixels()[0] / 402 * 2
    app.expect(0 < top(app, "line 5") < bar * 1.5 and top(app, "line 4") < top(app, "line 5"), f"line 5 is at the top: {top(app, 'line 5')}")
    app.tap_text("message")
    app.settle()
    app.shot("chat")
    app.type("one")
    app.cmd("key ENTER")
    app.wait_text("said one")
    app.settle()
    app.type("two")
    app.cmd("key ENTER")
    app.wait_text("said two")
    bar, last = app.wait_text("to end").rect, app.wait_text("said two").rect
    app.expect(last[3] <= bar[1], f"the last line is above the bar: {last}, {bar}")
    up = bar[1]
    app.tap_text("done")
    app.settle()
    app.expect(top(app, "to end") > up + 300, "the bar goes down with the keyboard")


def keyboard(app):
    page(app, "Bottom")
    was = top(app, "low field")
    title = top(app, "at top")
    app.tap_text("low field")
    app.settle()
    app.expect(was - top(app, "low field") > 400, "a page makes room for the keyboard")
    app.expect(top(app, "at top") == title, "from below only")
    app.tap_text("leave")
    app.settle()
    app.expect(top(app, "low field") == was, "and takes it back")
    page(app, "Ignores")
    app.tap_text("low field")
    app.settle()
    app.expect(top(app, "low field") == was, "ignoresSafeArea(.keyboard)")
    app.tap_text("leave")
    page(app, "Long")
    app.settle()
    low = max((n for n in app.nodes() if (n.text or n.desc).startswith("field ")), key=lambda n: n.rect[3] if n.rect[3] < 1600 else 0)
    name = low.text or low.desc
    app.tap_node(low)
    app.settle()
    app.shot("long")
    app.expect(top(app, name) < was - 400, f"{name} scrolls out from under the keyboard")


def scopes(app):
    page(app, "Scopes")
    app.tap_text("Search")
    app.tap_text("kind new")
    app.wait_text("scope new")


def across(app, y, like):
    """From where to where a line of the screen has such a color."""
    w, h, ch, rows = app.pixels()
    hits = [x for x in range(w) if like(*rows[y][x * ch:x * ch + 3])]
    return (hits[0], hits[-1]) if hits else (0, 0)


def effects(app):
    page(app, "Effects")
    app.wait_text("same 1")
    app.shot("effects")
    scale = app.pixels()[0] / 402
    names = {n.id: n.rect for n in app.nodes() if n.id}
    shake = app.wait_text("shake").rect
    y = int(shake[1] - 40 * scale - 60 * scale), int(shake[1] - 40 * scale)

    def red(r, g, b):
        return r > 200 and g < 100 and b < 100

    def orange(r, g, b):
        return r > 220 and 100 < g < 180 and b < 90
    before = across(app, y[0], red)
    blue = across(app, y[1], lambda r, g, b: b > 200 and r < 100)
    app.expect(before[1] > before[0] and abs(blue[0] - before[0] - 50 * scale) < 4, f"an effect of the app's own: {before}, {blue}")
    app.tap_text("shake")
    app.settle()
    app.expect(abs(across(app, y[0], red)[0] - before[0] - 50 * scale) < 4, "and moves with its value")
    wide = app.wait_text("wide").rect
    a = across(app, int((wide[1] + wide[3]) / 2 + 10 * scale), orange)
    app.expect(abs(a[1] - a[0] - 30 * scale) < 4, f"a layer from a preference: {a}")
    heart = names["heart"]
    app.expect(len(app.region(*heart)) > 5, "the heart is there")
    app.tap_text("bounce")
    app.settle()
    app.shot("bounced")
    app.expect(len(app.region(*heart)) == 1, "a symbol that has disappeared")


def keys(app):
    page(app, "Keys")
    for line in ("pixel right, undo there", "weight none, contrast standard, dim false", "plain false, voice false, shapes false, prominence standard",
                 "calendar true, zone true", "zone 7,200", "02:00", "1 year, 1 month", "-3 months"):
        app.wait_text(line)


def phases(app):
    page(app, "Phases")
    app.cmd("home")
    said(app, "phase inactive")
    said(app, "phase background")
    app.cmd("resume")
    said(app, "phase active")
    phases = [s.strip()[6:] for s in app.log if s.startswith("phase ")]
    app.expect(phases == ["inactive", "background", "inactive", "active"], f"each phase is seen: {phases}")
