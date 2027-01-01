def flow(app):
    with app.task("downloads"):
        if not app.has("Downloads"):
            app.tap("Library")
        app.tap("Downloads")
        app.wait_text("No download tasks")

    with app.task("theme"):
        app.tap("Done")
        app.tap("Settings")
        app.tap("Theme")
        app.tap("Dark")
        app.wait_text("Dark")
        app.no_text("Light")

    with app.task("restore"):
        app.relaunch()
        if app.has("Done"):
            app.tap("Done")
        app.tap("Settings")
        app.wait_text("Dark")

    with app.task("bookmarks"):
        app.tap("Done")
        app.tap("More")
        app.tap("Show Bookmarks")
        app.wait_text("No bookmarks")
