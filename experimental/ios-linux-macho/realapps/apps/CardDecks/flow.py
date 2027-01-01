"""Card Decks: a deck of one's own with a card in it, shown full screen, and the deck deleted again. Its toolbar has pictures only."""

ADD = ("Toolbar-Add", "Toolbar Add", "Add")
EMPTY = ("tap here to add cards to this deck", "no cards")
MORE = ("Cell-RightDetail", "Cell RightDetail", "UITableCellViewDisclosure")  # the arrow at the end of a row, which opens the editor
TEXT = "4725"  # the editor has caps lock on, which turns the case of typed letters around


def flow(app):
    with app.task("decks"):
        app.wait_text("Release Notes")
        app.tap("Done")
        app.no_text("Release Notes")
        app.wait_text("15 Minutes Timer")
        app.wait_text("0x10 Minutes Timer")

    with app.task("add-deck"):
        app.tap(ADD)
        app.wait_text(EMPTY)
        app.relaunch()
        app.scroll_to(EMPTY)
        app.wait_text(EMPTY)

    with app.task("add-card"):
        app.tap(EMPTY)
        app.wait_text("tap here to edit defaults for new cards")
        app.tap(ADD)
        app.tap(MORE)
        app.type(TEXT)
        app.back()
        app.wait_text("tap here to edit defaults for new cards")
        app.wait_text(TEXT)

    with app.task("show-card"):
        app.back()
        app.relaunch()
        app.scroll_to(TEXT)
        app.tap(TEXT)
        app.no_text("tap here to edit defaults for new decks")
        app.wait_text(TEXT)

    with app.task("delete-deck"):
        app.relaunch()
        app.scroll_to(TEXT)
        app.swipe("left", on=TEXT)
        app.tap("Delete")
        app.no_text(TEXT)
        app.relaunch()
        app.scroll_to("tap here to edit defaults for new decks")
        app.no_text(TEXT)
        app.wait_text("Estimation Sizes")
