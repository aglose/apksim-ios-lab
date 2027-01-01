def flow(app):
    with app.task("create"):
        app.tap("Close")
        app.type("20270115", into=("Search or create", "Search"))
        app.key("ENTER")
        app.wait_text("20270115")
        app.back()
        app.wait_text("20270115")

    with app.task("search"):
        app.relaunch()
        app.type("202701", into=("Search or create", "Search"))
        app.wait_text("202701")
        app.wait_text("20270115")

    with app.task("pin"):
        app.long_press("20270115")
        app.tap("Pin")
        app.long_press("20270115")
        app.wait_text("Unpin")
        app.scroll_to("Share")
        app.wait_text("Share")

    with app.task("remove"):
        app.scroll_to("Delete", direction="down")
        app.tap("Delete")
        app.no_text("20270115")
        app.relaunch()
        app.type("202701", into=("Search or create", "Search"))
        app.wait_text("202701")
        app.wait_text("Empty list")
        app.no_text("20270115")
