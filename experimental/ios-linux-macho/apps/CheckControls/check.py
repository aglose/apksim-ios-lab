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
    app.tap_text("More Info")
    app.wait_text("detail of Row 1")

    # A swipe shows the actions; a tap beside them closes the row and selects nothing.
    x, y = row(app, "Row 6")
    app.cmd(f"drag {width * 3 // 4} {y} {width // 2} {y} 300")
    app.settle()
    app.wait_text("Delete")
    app.shot("swiped")
    app.tap(width // 4, row(app, "Row 8")[1])
    app.no_text("Delete")
    app.wait_text("detail of Row 1")
    app.cmd(f"drag {width * 3 // 4} {y} {width // 2} {y} 300")
    app.settle()
    app.tap_text("Delete")
    app.wait_text("deleted Row 6")
    app.no_text("Row 6")
    # All the way across does it at once.
    y = row(app, "Row 7")[1]
    app.cmd(f"drag {width - 20} {y} 20 {y} 300")
    app.wait_text("deleted Row 7")
    app.no_text("Row 7")
    y = row(app, "Row 8")[1]
    app.cmd(f"drag {width // 4} {y} {width // 2} {y} 300")
    app.settle()
    app.tap_text("Pin")
    app.wait_text("pinned Row 8")
    app.no_text("Pin")

    # Editing: the minus asks first, the handle at the right moves a row.
    app.tap_text("Edit")
    app.wait_text("Done")
    app.shot("editing")
    app.tap(40, row(app, "Row 2")[1])
    app.tap_text("Delete")
    app.wait_text("deleted Row 2")
    y, to = row(app, "Row 0")[1], row(app, "Row 4")[1]
    app.cmd(f"touch down {width - 40} {y}")
    for i in range(1, 11):
        app.cmd(f"touch move {width - 40} {y + (to - y) * i // 10}")
    app.shot("moving")
    app.cmd(f"touch up {width - 40} {to}")
    app.wait_text("moved 0 to 3")
    app.settle()
    want = ["Row 1", "Row 3", "Row 4", "Row 0", "Row 5", "Row 8"]
    got = [n.text for n in sorted(app.nodes(), key=lambda n: n.rect[1]) if n.text in want]
    app.expect(got == want, f"after moving: {got}")
    app.tap_text("Done")
    app.wait_text("Edit")
