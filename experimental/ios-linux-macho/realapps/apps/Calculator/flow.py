def flow(app):
    with app.task("multiply"):
        for key in ("1", "2", "x", "3", "="):
            app.tap(key)
        app.wait_text("36")

    with app.task("subtract"):
        for key in ("-", "7", "="):
            app.tap(key)
        app.wait_text("29")

    with app.task("correct"):
        for key in ("AC", "8", "+", "x", "7", "="):
            app.tap(key)
        app.wait_text("56")

    with app.task("negative"):
        app.tap("+/-")
        app.wait_text("-56")
