def flow(app):
    with app.task("estimate"):
        app.type("100", into="0.00")
        app.scroll_to("You Make")
        app.wait_text("$100.00")
        app.wait_text("$86.35")

    with app.task("shipping"):
        app.scroll_to("0.00", direction="down")
        app.tap("0.00", nth=-1)
        app.type("10")
        app.scroll_to("You Make")
        app.wait_text("$10.00")
        app.wait_text("$110.00")
        app.wait_text("$76.35")

    with app.task("promote"):
        app.scroll_to("Promoted Listing", direction="down")
        app.toggle("Promoted Listing")
        app.scroll_to("Promoted Fee")
        app.wait_text("$5.50")
        app.scroll_to("You Make")
        app.wait_text("5.0% Ad Rate")
        app.wait_text("$70.85")
