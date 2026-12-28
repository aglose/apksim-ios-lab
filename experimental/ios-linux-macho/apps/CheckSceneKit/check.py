"""The app checks itself."""

GAPS = {"SceneKit: scenes are read from .dae, .obj and its own .scn files"}


def check(app):
    line = app.wait_for("the result", lambda: next((s for s in list(app.log) if s.endswith(" failed")), None), 90)
    app.expect(line.endswith(", 0 failed"), "\n".join([s for s in app.log if "FAIL" in s] + [line]))
