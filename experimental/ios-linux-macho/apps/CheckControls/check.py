"""Tables and controls: what the app checks by itself at launch, then what needs a finger."""


def node(app, text):
    return app.wait_for(f"{text!r}", lambda: next((n for n in app.nodes() if text in (n.text, n.desc)), None))


def row(app, text):
    l, t, r, b = node(app, text).rect
    return (l + r) // 2, (t + b) // 2


def check(app):
    last = app.wait_for("the result", lambda: next((s for s in app.log if s.endswith(" failed")), None), 60)
    app.expect(last.endswith(" 0 failed"), last)
    width = app.pixels()[0]

    # Selection, by the text, by the empty part of a row, and not at the end of a scroll.
    app.wait_text("ready")
    app.shot("rows")
    app.tap_text("Row 4")
    app.wait_text("selected Row 4")
    app.tap(width * 3 // 4, row(app, "Row 5")[1])
    app.wait_text("selected Row 5")
    x, y = row(app, "Row 9")
    app.cmd(f"drag {x} {y} {x} {y - 300} 300")
    app.settle()
    app.wait_text("selected Row 5")
    app.cmd(f"drag {x} {y - 300} {x} {y + 300} 300")
    app.settle()
    app.cmd("tap %d %d" % (width - 60, row(app, "Row 1")[1]))
    app.wait_text("detail of Row 1")
