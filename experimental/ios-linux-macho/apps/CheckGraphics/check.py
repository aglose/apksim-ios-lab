"""The app checks bitmaps and numbers itself; here is what reaches the screen of a drawn view and of an image view."""

# What the app does on purpose and the kit has no answer for.
GAPS = ["-[NSAttributedString initWithData:options:documentAttributes:error:]: RTF"]


def check(app):
    line = app.wait_for("the result", lambda: next((s for s in app.log if s.endswith(" failed")), None))
    app.expect(line.endswith(", 0 failed"), "\n".join([s for s in app.log if s.startswith("FAIL")] + [line]))
    app.settle()
    width, height, size, rows = app.pixels()
    for name in ("Drawn", "Image"):
        n = app.wait_for(name, lambda: next((n for n in app.nodes() if name in (n.text, n.desc)), None))
        left, top, right, bottom = n.rect
        app.expect(right - left == 200 and bottom - top == 200, f"{name} is at {n.rect}")
        for x, y, color in ((10, 10, (255, 0, 0)), (190, 190, (0, 0, 255)), (100, 100, (0, 255, 0)), (66, 66, (255, 0, 0)),
                            (100, 64, (0, 255, 0)), (100, 56, (255, 0, 0)), (100, 136, (0, 255, 0)), (100, 144, (0, 0, 255))):
            c = tuple(rows[top + y][(left + x) * size:(left + x) * size + 3])
            app.expect(all(abs(a - b) <= 2 for a, b in zip(c, color)), f"{name} at {x},{y} is {c}, not {color}")
