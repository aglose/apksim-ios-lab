def check(app):
    last = app.wait_for("the result", lambda: next((s for s in app.log if s.endswith(" failed")), None), 60)
    app.expect(last.endswith(" 0 failed"), last)
