def flow(app):
    with app.task("category"):
        app.tap("Settings")
        app.tap("Library")
        app.scroll_to("Categories")
        app.tap("Categories")
        app.tap(("Add", "plus"))
        app.type("2026", into="Category Name")
        app.tap("OK")
        app.wait_text("2026")

    with app.task("rename"):
        app.long_press("2026")
        app.tap("Rename")
        app.type("2027", into="Category Name")
        app.tap("OK")
        app.wait_text("2027")
        app.no_text("2026")

    with app.task("restore"):
        app.relaunch()
        app.tap("Settings")
        app.tap("Library")
        app.scroll_to("Categories")
        app.tap("Categories")
        app.wait_text("2027")

    with app.task("delete"):
        app.long_press("2027")
        app.tap("Delete")
        app.no_text("2027")
