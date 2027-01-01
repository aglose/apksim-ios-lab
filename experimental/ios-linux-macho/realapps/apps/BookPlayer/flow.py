def flow(app):
    with app.task("folder"):
        app.tap("More")
        app.tap("Create folder")
        app.type("2026", into="New Folder")
        app.tap("Create")
        app.no_text("Create a new folder")
        app.wait_text("2026")

    with app.task("series"):
        app.tap("2026")
        app.tap("More")
        app.tap("Create folder")
        app.type("12", into="New Folder")
        app.tap("Create")
        app.no_text("Create a new folder")
        app.wait_text("12")

    with app.task("restore"):
        app.relaunch()
        app.tap("2026")
        app.wait_text("12")

    with app.task("import"):
        app.tap("12")
        app.tap("More")
        app.wait_text("Import files")
        app.wait_text("Create folder")
