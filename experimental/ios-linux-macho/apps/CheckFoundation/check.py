import pathlib

GAPS = {"NSXPCConnection: there is no other process to connect to", "NSXPCListener: nobody can connect to it"}


def result(app, launch):
    lines = app.wait_for("the result", lambda: [s for s in app.log if s.endswith(" failed")][launch:])
    app.expect(lines[0].endswith(" 0 failed"), "\n".join([s for s in app.log if s.startswith("FAIL")] + lines))


def check(app):
    result(app, 0)
    app.relaunch("--locale", "de_DE")  # the same data: the app finds its marker and checks what the first launch left
    result(app, 1)
    import_defaults(app)


def import_defaults(app):
    """import-data replaces what the app has in memory of its files too, also when it was not saved yet or a thread saves it meanwhile."""
    archive = pathlib.Path(app.tmp.name) / "data.zip"
    app.cmd("permission grant notifications")
    app.cmd("permission deny camera")
    app.cmd("open check://mark/imported")
    app.cmd(f"export-data {archive}")
    for how in 3 * ["set"] + 40 * ["save"]:  # the thread has to be at the file in a short moment
        app.cmd(f"open check://{how}/replaced")
        app.cmd("permission grant camera")
        app.cmd(f"import-data {archive}")
        app.cmd("open check://show")
        app.wait_text("mark imported, cookie imported, secret imported, reminder imported, camera 2")
