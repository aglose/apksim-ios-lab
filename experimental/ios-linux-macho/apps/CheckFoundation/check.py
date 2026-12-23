def result(app, launch):
    lines = app.wait_for("the result", lambda: [s for s in app.log if s.endswith(" failed")][launch:])
    app.expect(lines[0].endswith(" 0 failed"), "\n".join([s for s in app.log if s.startswith("FAIL")] + lines))


def check(app):
    result(app, 0)
    app.relaunch("--locale", "de_DE")  # the same data: the app finds its marker and checks what the first launch left
    result(app, 1)
