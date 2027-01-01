import re


def flow(app):
    with app.task("presets"):
        app.tap("Settings")
        app.tap("Presets Language")
        french = re.compile(r"(?i)^français$")
        app.scroll_to(french)
        app.tap(french)
        app.back()
        app.wait_text("French")

    with app.task("restore"):
        app.relaunch()
        app.tap("Settings")
        app.wait_text("Presets Language")
        app.wait_text("French")

    with app.task("automatic"):
        app.tap("Presets Language")
        app.tap("Automatic")
        app.back()
        app.wait_text("English")
        app.no_text("French")
