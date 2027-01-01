def flow(app):
    with app.task("create"):
        app.tap("Add Habit")
        app.type("10000", into=("nameTextField", "Read a book, Meditate etc."))
        app.tap("Save")
        app.no_text("Add New Habit")
        app.wait_text("10000")

    with app.task("review"):
        app.tap("10000")
        app.wait_text("every day")
        app.wait_text("Habit Strength")
        app.swipe("left", on="Habit Strength", full=True)
        app.wait_text("Completions")
        app.wait_text("Month: +0")

    with app.task("edit"):
        app.tap(("Edit", "editHabit"))
        app.tap("nameTextField")
        app.key("DEL", times=5)
        app.type("12000")
        app.tap("Save")
        app.wait_text("12000")
        app.relaunch()
        app.wait_text("12000")

    with app.task("delete"):
        app.tap("12000")
        app.tap(("Edit", "editHabit"))
        app.scroll_to("Delete Habit")
        app.tap("Delete Habit")
        app.relaunch()
        app.wait_text("Add Habit")
        app.no_text("12000")
