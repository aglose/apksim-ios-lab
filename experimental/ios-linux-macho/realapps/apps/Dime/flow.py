def local_ledger(app):
    # DataSafetyAlerts can defer this notice until after the welcome pages.
    app.wait_text("Add New Transaction")
    if app.has("iCloud Sync is paused"):
        app.tap("OK")
        app.no_text("iCloud Sync is paused")


def flow(app):
    with app.task("account"):
        app.tap("Get Started", seconds=30)
        app.tap("New Account", seconds=30)
        app.type("4444", into="Account Name")
        app.tap("Add Account")
        app.wait_text("4444")
        app.no_text("Account Name")

    with app.task("categories"):
        app.tap("Continue")
        app.wait_text("Categories")
        app.wait_text("Food")
        app.tap("Continue")
        app.tap("Not Now")
        local_ledger(app)
        app.wait_text("Add New Transaction")

    with app.task("expense"):
        app.tap("Add New Transaction")
        app.tap("1")
        app.tap("2")
        app.tap("5")
        app.type("7138", into="Note")
        app.key("ENTER")
        app.tap("submit")
        app.no_text("submit")
        app.wait_text("7138")
        app.wait_text("-$125.00")

    with app.task("rename"):
        app.relaunch()
        local_ledger(app)
        app.wait_text("7138")
        app.tap(("Settings tab", "Settings"))
        app.tap("Accounts")
        app.wait_text("New Account")
        app.no_text("Settings tab")
        app.tap("4444")
        app.wait_text("Save")
        app.type("4")
        app.tap("Save")
        app.wait_text("44444")
        app.no_text("4444")

    with app.task("restore"):
        app.relaunch()
        local_ledger(app)
        app.wait_text("7138")
        app.wait_text("-$125.00")
        app.tap(("Settings tab", "Settings"))
        app.tap("Accounts")
        app.wait_text("44444")
        app.no_text("Get Started")
