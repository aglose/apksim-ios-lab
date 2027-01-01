def flow(app):
    with app.task("folder"):
        app.tap(("Add", "plus"))
        app.tap("Add Folder")
        app.type("Science", into="Name")
        app.tap("Add", nth=-1)
        app.no_text("Add Folder")
        app.scroll_to("Science")
        app.wait_text("Science")

    with app.task("rename"):
        app.long_press("Science")
        app.tap("Rename")
        app.replace("Name", "Astronomy")
        app.tap("Rename")
        app.wait_text("Astronomy")
        app.no_text("Science")

    with app.task("restore"):
        app.relaunch()
        app.scroll_to("Astronomy")
        app.wait_text("Astronomy")

    with app.task("delete"):
        app.long_press("Astronomy")
        app.tap("Delete")
        app.wait_text("Delete Folder")
        app.tap("Delete")
        app.no_text("Delete Folder")
        app.no_text("Astronomy")
