def flow(app):
    with app.task("create"):
        app.tap("Add")
        app.type("202701", into="Title")
        app.type("101", into="Name")
        app.tap("New attendee")
        app.type("102")
        app.tap("Add", nth=-1)
        app.no_text("New sync-up")
        app.wait_text("202701")
        app.tap("202701")
        app.wait_text("101")
        app.wait_text("102")

    with app.task("edit"):
        app.tap("Edit")
        app.tap(("Title", "202701"))
        app.key("DEL", times=6)
        app.type("202702")
        app.tap("Done")
        app.wait_text("202702")
        app.wait_text("101")
        app.wait_text("102")

    with app.task("restore"):
        app.relaunch()
        app.tap("202702")
        app.wait_text("101")
        app.wait_text("102")

    with app.task("delete"):
        app.scroll_to("Delete")
        app.tap("Delete")
        app.wait_text("Delete?")
        app.tap("Yes")
        app.wait_text("Daily Sync-ups")
        app.relaunch()
        app.wait_text("Daily Sync-ups")
        app.no_text("202702")
