def flow(app):
    with app.task("profile"):
        app.tap("Get Started")
        app.toggle("I agree to these terms")
        app.toggle("I have read this policy")
        app.tap("Continue")
        app.type("111", into="Your name")
        app.tap("Units")
        app.tap("Metric")
        app.tap("Continue")
        app.tap("Skip")
        app.wait_text("You’re all set, 111")

    with app.task("units"):
        app.tap("Finish")
        app.tap("Settings")
        app.wait_text("111")
        app.tap("Unit Settings")
        app.wait_text("Distance Unit")
        app.wait_text("km")
        app.wait_text("Speed Unit")
        app.wait_text("km/hr")

    with app.task("edit"):
        app.back()
        app.tap("111")
        app.tap(("Your name", "111"), nth=-1)
        app.type("1")
        app.tap("Save")
        app.wait_text("1111")
        app.wait_text("Unit Settings")

    with app.task("restore"):
        app.relaunch()
        app.tap("Settings")
        app.wait_text("1111")
        app.no_text("111")
