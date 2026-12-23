def check(app):
    last = app.wait_for("the result", lambda: next((s for s in app.log if s.endswith(" failed")), None), 90)
    app.expect(last.endswith(" 0 failed"), "\n".join(s for s in app.log if s.startswith("FAIL")) or last)
