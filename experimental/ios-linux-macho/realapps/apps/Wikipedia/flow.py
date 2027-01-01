def flow(app):
    with app.task("languages"):
        app.tap("App Onboarding Next Button", seconds=40)
        app.wait_text("App Onboarding Exploration View")
        app.tap("App Onboarding Next Button")
        app.tap("App Onboarding Add Languages Button")
        app.wait_text("Language Selection Preferred Language en")

    with app.task("add"):
        add = "Preferred Languages Add Language Button"
        app.scroll_to(add)
        app.tap(add)
        french = "Language Selection Language fr"
        app.scroll_to(french, tries=40)
        app.tap(french)
        app.wait_text("Language Selection Preferred Language fr")

    with app.task("finish"):
        app.tap(("Cancel", "Close"))
        app.tap("App Onboarding Skip Button")
        app.tap("Saved")
        app.wait_text("No saved pages yet")

    with app.task("restore"):
        app.relaunch()
        app.tap(("Profile", "Profile with unread badge"))
        app.tap("Settings")
        app.tap("My languages")
        app.wait_text("Language Selection Preferred Language fr")
