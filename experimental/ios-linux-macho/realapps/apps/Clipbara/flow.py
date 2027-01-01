def flow(app):
    with app.task("organize"):
        app.tap("Later")
        if app.has("Not Now"):
            app.tap("Not Now")
        app.tap("collectionButton")
        app.tap("New Pinboard")
        app.type("2026", into="Name")
        app.tap("Create")
        app.wait_text("More for 2026")

    with app.task("rename"):
        app.tap("More for 2026")
        app.tap("Rename")
        app.tap(("Name", "2026"))
        app.key("DEL", times=4)
        app.type("2027")
        app.tap("Save")
        app.wait_text("More for 2027")
        app.no_text("More for 2026")

    with app.task("restore"):
        app.relaunch()
        app.tap("collectionButton")
        app.wait_text("More for 2027")

    with app.task("delete"):
        app.tap("More for 2027")
        app.tap("Delete Pinboard")
        app.wait_text('Delete "2027"?')
        app.tap("Delete Pinboard", nth=-1)
        app.wait_text("New Pinboard")
        app.no_text("More for 2027")
