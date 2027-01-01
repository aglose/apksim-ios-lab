def flow(app):
    with app.task("wallet"):
        app.tap("Wallets")
        app.tap("Add Wallet")
        app.type("2026", into="Name, e.g. Savings or Travel Card")
        app.tap("Save")
        app.no_text("New Wallet")
        app.wait_text("Bank")
        app.wait_text("2026")

    with app.task("rename"):
        app.tap("2026")
        app.tap("Edit")
        app.wait_text("Edit Wallet")
        app.tap(("Name, e.g. Savings or Travel Card", "2026"))
        app.key("DEL", times=4)
        app.type("2027")
        app.tap("Save")
        app.wait_text("2027")
        app.no_text("2026")
        app.back()
        app.wait_text("2027")

    with app.task("category"):
        app.tap("Settings")
        app.scroll_to("Manage Categories")
        app.tap("Manage Categories")
        app.tap("Add Category")
        app.type("2028", into="Name")
        app.tap("Save")
        app.no_text("New Category")
        app.scroll_to("2028")
        app.wait_text("2028")

    with app.task("restore"):
        app.relaunch()
        app.tap("Wallets")
        app.wait_text("2027")
        app.tap("Settings")
        app.scroll_to("Manage Categories")
        app.tap("Manage Categories")
        app.scroll_to("2028")
        app.wait_text("2028")
