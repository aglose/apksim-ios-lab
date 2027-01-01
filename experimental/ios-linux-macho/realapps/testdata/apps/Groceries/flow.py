def flow(app):
    with app.task("add"):
        app.type("Milk", into="New item")
        app.key("ENTER")
        app.wait_text("Milk", seconds=1)
    with app.task("keep"):
        app.relaunch()
        app.wait_text("Milk", seconds=1)
    with app.task("remove"):
        app.swipe("left", on="Milk")
        app.tap("Delete")
        app.no_text("Milk", seconds=1)
