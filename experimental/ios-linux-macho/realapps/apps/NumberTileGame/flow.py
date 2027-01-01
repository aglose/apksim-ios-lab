import re


def flow(app):
    with app.task("play"):
        app.tap("Play Game")
        app.wait_text("SCORE: 0")
        app.wait_text("2")
        app.expect(app.count("2") == 2, "two starting tiles")

    with app.task("merge"):
        points = re.compile(r"^SCORE: [1-9][0-9]*$")
        # New tiles appear at random. Stop at the first scoring move.
        for direction in ("left", "up", "right", "down") * 8:
            app.swipe(direction)
            if app.has(points):
                break
        app.wait_text(points)

    with app.task("new-game"):
        app.relaunch()
        app.tap("Play Game")
        app.wait_text("SCORE: 0")
        app.no_text(points)
