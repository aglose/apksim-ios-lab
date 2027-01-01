"""Card Decks: a deck of one's own with a card in it, shown full screen, and the deck deleted again. Its toolbar has pictures only."""

ADD = ("Toolbar-Add", "Toolbar Add", "Add")
EMPTY = ("tap here to add cards to this deck", "no cards")
TEXT = "Ring the bell"


def flow(app):
    with app.task("decks"):
        app.wait_text("Release Notes")
        app.tap("Done")
        app.no_text("Release Notes")
        app.wait_text("Red, Yellow, Green")
        app.wait_text("Yes, No, Perhaps")

    with app.task("add-deck"):
        app.tap(ADD)
        app.wait_text(EMPTY)
        app.relaunch()
        app.wait_text(EMPTY)

    with app.task("add-card"):
        app.tap(EMPTY)
        app.wait_text("tap here to edit defaults for new cards")
        app.tap(ADD)
        app.tap(("More Info", "More info"))
        app.type(TEXT)
        app.back()
        app.wait_text("tap here to edit defaults for new cards")
        app.wait_text(TEXT)

    with app.task("show-card"):
        app.back()
        app.relaunch()
        app.tap(TEXT)
        app.no_text("tap here to edit defaults for new decks")
        app.wait_text(TEXT)

    with app.task("delete-deck"):
        app.relaunch()
        app.swipe("left", on=TEXT)
        app.tap("Delete")
        app.no_text(TEXT)
        app.relaunch()
        app.wait_text("Yes, No, Perhaps")
        app.no_text(TEXT)
