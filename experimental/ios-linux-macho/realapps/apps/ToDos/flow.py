def flow(app):
    with app.task("create"):
        app.tap("Add Reminder")
        app.type("2026", into="Name")
        app.back()
        app.wait_text("2026")
        app.no_text("No Reminders")

    with app.task("second"):
        app.tap("Add Section")
        app.type("2027", into="Name")
        app.back()
        app.tap("2027")
        app.wait_text("New Reminder")
        app.wait_text("2027")
        app.wait_text("0")

    with app.task("restore"):
        app.relaunch()
        app.wait_text("2026")
        app.wait_text("2027")

    with app.task("reminder"):
        app.tap("2027")
        app.wait_text("New Reminder")
        app.tap("New Reminder")
        app.wait_text("1")
        app.back()
        app.relaunch()
        app.tap("2027")
        app.wait_text("New Reminder")
        app.wait_text("2027")
        app.wait_text("1")
