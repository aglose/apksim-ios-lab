import re


def flow(app):
    with app.task("record"):
        app.tap("Start Tracking")
        app.tap("Pause")
        app.wait_text("Resume")
        app.no_text("Start Tracking")

    with app.task("resume"):
        app.tap("Resume")
        app.wait_text("Pause")
        app.tap("Save")
        app.wait_text("Enter GPX session name")

    with app.task("save"):
        app.wait_text(re.compile(r"^\d\d-[A-Za-z]+-\d{4}-\d{4}$"))
        app.tap("Clear text")
        app.type("202701")
        app.wait_text("202701")
        app.tap("Save", nth=-1)
        app.no_text("Save as")
        app.tap("Save")
        app.wait_text("202701")

    with app.task("reset"):
        app.tap("Cancel")
        app.tap("Reset")
        app.wait_text("Select option")
        app.tap("Reset", nth=-1)
        app.wait_text("Start Tracking")
        app.no_text("Pause")
