"""CheckFlutter: an app of Flutter's, tapped by the texts that it says to VoiceOver, with some of its pixels looked at."""
import re


def check(app):
    app.cmd("voiceover on")
    app.wait_text("Count 0", 60)
    app.keep("start")
    app.tap_text("Add one")
    app.tap_text("Add one")
    app.wait_text("Count 2")

    app.tap_node(field(app))
    app.type("Ada")
    app.wait_text("Hello, Ada")
    app.cmd("key backspace")
    app.wait_text("Hello, Ad")
    app.keep("typed")
    app.cmd("key enter")  # done: the keyboard goes
    app.settle()

    slider = app.wait_for("the slider", lambda: next((n for n in app.nodes() if "50 of 100" in n.line), None))
    x1, y1, x2, y2 = slider.rect
    app.cmd(f"drag {(x1 + x2) // 2} {(y1 + y2) // 2} {x2 - 60} {(y1 + y2) // 2} 400")
    app.wait_for("a higher level", lambda: level(app) > 50)

    app.tap_text("Ask")
    app.wait_text("Really?")
    app.keep("dialog")
    app.tap_text("Yes")
    app.wait_text("Answer: yes")
    app.no_text("Really?")

    app.wait_text("The bar is small")
    app.tap_text("Move the bar")
    app.wait_text("The bar is wide")
    picture = app.wait_for("the picture", lambda: app.find("Four squares"))
    x1, y1, x2, y2 = picture.rect
    w, h = x2 - x1, y2 - y1
    corners = [((x1 + w * i // 4, y1 + h * j // 4), c) for i, j, c in ((1, 1, (255, 0, 0)), (3, 1, (0, 255, 0)), (1, 3, (0, 0, 255)), (3, 3, (255, 255, 0)))]
    for (x, y), colour in corners:
        app.expect(tuple(app.pixel(x, y)[:3]) == colour, f"the picture at {x}, {y}: {app.pixel(x, y)}, not {colour}")
    app.wait_text("שלום, 12 תפוחים")
    app.keep("moved")

    app.tap_text("Show the rows")
    app.wait_text("Row 3")
    row = app.find("Row 8").rect
    x = (row[0] + row[2]) // 2
    app.cmd(f"drag {x} {row[3]} {x} {app.find('Row 1').rect[3]} 500")
    app.settle()
    app.no_text("Row 0")
    app.tap_text("Row 12")
    app.wait_text("Chosen: 12")
    app.keep("rows")
    app.tap_text("Back")
    app.wait_text("Count 2")
    app.expect(app.gaps() == set(), app.tail())


def field(app):
    return app.wait_for("the text field", lambda: next((n for n in app.nodes() if "Name" in (n.text, n.desc, n.id)), None))


def level(app):
    return next((int(m[1]) for n in app.nodes() if (m := re.fullmatch(r"Level (\d+)", n.text))), 0)
