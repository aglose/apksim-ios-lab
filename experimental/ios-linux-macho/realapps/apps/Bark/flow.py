def flow(app):
    with app.task("archive"):
        app.tap("Settings")
        app.wait_text("Archive by Default")
        app.expect(app.is_on("Archive by Default"), "archive starts enabled")
        app.toggle("Archive by Default")
        app.expect(not app.is_on("Archive by Default"), "archive disabled")

    with app.task("restore"):
        app.relaunch()
        app.tap("Settings")
        app.wait_text("Archive by Default")
        app.expect(not app.is_on("Archive by Default"), "archive remains disabled")
        app.toggle("Archive by Default")
        app.expect(app.is_on("Archive by Default"), "archive enabled again")

    with app.task("backup"):
        app.tap("Export/Import")
        app.tap("Export")
        # The system renders the JSON filename in a separate process.
        app.wait_text("ActivityListView")
        app.wait_text("ShareSheet.RemoteContainerView")
