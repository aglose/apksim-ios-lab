"""What the apps written from the documentation showed to be wrong, each on a page that is opened by its name."""


def page(app, name):
    app.cmd("open checkuiapps://" + name)
    app.settle()


def tokens(app):
    page(app, "Tokens")
    app.wait_text("text '' tokens Fig")
    app.tap_text("Add lime")
    app.wait_text("text '' tokens Fig,Lime")
    app.wait_text("Find fruit (Fig, Lime)")  # the field, without its prompt
    app.tap_text("Find fruit")
    app.type("pl")
    app.tap_text("Take plum")
    app.wait_text("text '' tokens Fig,Lime,Plum")
    app.wait_text("Find fruit (Fig, Lime, Plum)")
    app.cmd("key DEL")
    app.wait_text("text '' tokens Fig,Lime")
    app.tap_text("Cancel")
    app.wait_text("text '' tokens ")
    app.wait_text("Find fruit")


def columns(app):
    page(app, "Columns")
    app.tap_text("letter 2")
    app.wait_text("shows 2")
    app.cmd("back")
    app.wait_text("Letters 0")
    app.tap_text("letter 3")
    app.wait_text("shows 3")
    app.tap_text("Throw away")
    app.wait_text("Letters 0")
    app.no_text("Throw away")
    app.tap_text("Edit")
    app.tap_text("letter 1")
    app.tap_text("letter 4")
    app.tap_text("Done")
    w, h = app.pixels()[:2]
    app.cmd(f"swipe 4 {h // 2} {w * 3 // 4} {h // 2}")  # from the edge: back, not what is behind the row
    app.wait_text("the first column")


def check(app):
    app.wait_text("page none")
    for f in (tokens, columns):
        f(app)
