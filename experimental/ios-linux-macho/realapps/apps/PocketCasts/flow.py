def flow(app):
    with app.task("guest"):
        app.tap("Get Started")
        app.tap("Not Now")
        # Recommendations wait for the catalogue offline. MainTabBarController
        # records the first launch when presenting onboarding, so reopen as a guest.
        app.wait_text("Import")
        app.relaunch()
        close = ("close", "Close")
        app.wait_text(("Profile", *close), seconds=30)
        if app.has(close):
            app.tap(close)
        app.wait_text("Profile")
        app.no_text("Get Started")

    with app.task("archive"):
        app.tap("Profile")
        app.tap("Pocket Casts Settings")
        app.tap("Auto Archive")
        app.tap("Played Episodes")
        app.tap("After 24 Hours")
        app.no_text("Archive Played")
        app.wait_text("After 24 Hours")

    with app.task("starred"):
        app.toggle("Include Starred Episodes")
        app.wait_text("Starred episodes will be auto archived")

    with app.task("restore"):
        app.relaunch()
        app.tap("Profile")
        app.tap("Pocket Casts Settings")
        app.tap("Auto Archive")
        app.wait_text("After 24 Hours")
        app.wait_text("Starred episodes will be auto archived")
