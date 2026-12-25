"""From right to left, with the user's text size, with the screen on its side, and in other digits: each page is opened by its name."""
import re


def page(app, name):
    app.cmd("open checkuidirection://" + name)
    app.settle()


def fills(app):
    page(app, "Fills")
    scale = float(re.search(r"@([\d.]+)x", app.cmd("display"))[1])

    def red(name, x):
        a, b, _, d = app.find(name).rect
        r, g, *_ = app.pixel(a + (110 + x) * scale, (b + d) / 2)
        return r > 150 and g < 120

    def look(wanted):
        app.settle()
        for name in ("gradient", "radial", "scaled", "visual", "slider", "progress", "gauge"):
            got = [red(name, 20), red(name, 180)]
            app.expect(got == wanted, f"red at the left and the right of {name}: {got}")

    look([True, False])
    a, b, _, d = app.find("symbol").rect

    def halves():
        """How much red is in the left and in the right half of the symbol."""
        sides = [app.region(a + (110 + x) * scale, b, a + (210 + x) * scale, d) for x in (0, 100)]
        return [sum(n for (r, g, *_), n in s.items() if r > 150 and g < 120) for s in sides]

    before = halves()
    app.expect(abs(before[0] - before[1]) > 50, f"a symbol that is not the same in a mirror: {before}")
    app.tap_text("Turn")
    look([False, True])
    after = halves()
    app.expect(all(abs(x - y) < 50 for x, y in zip(after, before[::-1])), f"a symbol that points forward has turned: {before} {after}")
    app.tap_text("Turn")
    look([True, False])
    app.expect(halves() == before, "and back")


def leaves(app):
    page(app, "Leaves")
    app.wait_text("leaf 0")

    def swipe(way):
        width, height = app.pixels()[:2]
        x, y = width // 2, height * 2 // 3
        app.cmd(f"swipe {x - way * width // 3} {y} {x + way * width // 3} {y} 200")
        app.settle()

    swipe(1)
    app.wait_text("at 1")
    app.wait_text("leaf 1")
    app.cmd("rotate left")
    app.settle()
    app.wait_text("at 1")
    app.wait_text("leaf 1")
    app.cmd("rotate portrait")
    app.settle()
    swipe(-1)
    app.wait_text("at 0")
    app.tap_text("Last")
    app.settle()
    app.wait_text("leaf 2")
    app.tap_text("Turn")
    app.settle()
    app.wait_text("leaf 2")
    swipe(1)
    app.wait_text("at 1")


def around(app):
    page(app, "Around")
    app.wait_text("root right xLarge high")
    app.tap_text("Further")
    app.wait_text("page right xLarge high")
    app.settle()
    width, height = app.pixels()[:2]
    app.cmd(f"swipe {width - 2} {height // 2} {width // 4} {height // 2} 200")
    app.wait_text("root right xLarge high")
    app.no_text("page right xLarge high")
    app.tap_text("Sheet")
    app.wait_text("sheet right xLarge high")
    app.settle()
    app.cmd("rotate left")
    app.wait_text("sheet right xLarge low")
    app.cmd("rotate portrait")
    app.wait_text("sheet right xLarge high")
    app.cmd("text-size accessibility-large")
    app.wait_text("sheet right xLarge high")
    app.cmd("text-size large")
    app.tap_text("Close")
    app.settle()


def digits(app):
    page(app, "Digits")
    for text in ("١٢", "١:٠٠:٠٠", "٢٨"):
        app.wait_text(text)
    own = [n.text for n in app.nodes() if n.text and re.search("[0-9]", n.text)]
    app.expect(not own, f"no other digits: {own}")


def check(app):
    for f in (fills, leaves, around, digits):
        f(app)
