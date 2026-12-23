EXITS = 0


def check(app):
    app.wait_exit(0, 60)
    lines = [s for s in app.log if s.endswith(" failed") or s.startswith("FAIL")]
    app.expect(lines and lines[-1].endswith(" 0 failed"), "\n".join(lines) or "no result")
