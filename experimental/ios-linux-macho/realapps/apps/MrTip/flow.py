"""Mr. Tip: a bill of 80, a tip of 20 % and two people make 48 for each of them. Saved, looked at, in euros, and deleted."""


def beside(app, label, value):
    """The line of the saved bill that is called `label` says `value`."""
    return any(abs(a.rect[1] - b.rect[1]) < 10 for a in app.nodes() if a.text == label for b in app.nodes() if b.text == value)


def flow(app):
    with app.task("calculate"):
        app.tap("Bill amount")
        app.type("80")
        app.tap("Done")
        app.scroll_to("$47.20")  # 18 % is set
        app.scroll_to("$94.40")
        app.scroll_to("20%", direction="down")
        app.tap("20%")
        app.scroll_to("$48.00")
        app.scroll_to("$96.00")
        app.wait_text("$48.00")
        app.scroll_to("$16.00")
        app.wait_text("$16.00")

    with app.task("save"):
        app.scroll_to("Save this bill")
        app.tap("Save this bill")
        app.wait_text("Your bill is in Activity.")
        app.tap("Done", nth=-1)
        app.tap("Activity")
        app.wait_text("$48.00 each")
        app.relaunch()
        app.tap("Activity")
        app.wait_text("$48.00 each")

    with app.task("details", go_on=True):
        app.no_text("Per person")
        app.tap("$48.00 each")
        app.scroll_to("Per person")
        for label, value in (("Subtotal", "$80.00"), ("Tip", "$16.00"), ("Total", "$96.00"), ("Per person", "$48.00")):
            app.expect(beside(app, label, value), f"the line {label} to say {value}")

    with app.task("currency", go_on=True):
        app.relaunch()
        app.tap("More")
        app.scroll_to("Currency")
        app.shot("currency-row")
        app.tap("Currency")
        app.shot("currency-menu")
        app.tap("EUR")
        app.wait_text("EUR")
        app.relaunch()
        app.tap("Bill amount")
        app.type("80")
        app.tap("Done")
        app.scroll_to("20%")
        app.tap("20%")
        app.scroll_to("\u20ac48.00")
        app.wait_text("\u20ac48.00")

    with app.task("delete"):
        app.relaunch()
        app.tap("Activity")
        app.tap("$48.00 each")  # the saved bill keeps its own currency
        app.scroll_to("Delete bill")
        app.tap("Delete bill")
        app.tap("Delete permanently")
        app.wait_text("Nothing on the tab.")
        app.relaunch()
        app.tap("Activity")
        app.wait_text("Nothing on the tab.")
