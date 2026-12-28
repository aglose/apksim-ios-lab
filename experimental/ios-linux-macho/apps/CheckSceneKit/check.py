"""The app checks itself."""

GAPS = {"SceneKit: scenes are read from .dae, .obj and its own .scn files",
        "Metal: shader source that does not compile here: program_source:71: error: use of undeclared identifier 'this'",  # on purpose
        "SceneKit: a shader modifier could not be compiled; the log says why",
        "SceneKit: a pass of a technique was left out, as its functions are missing or do not fit; the log says why"}


def check(app):
    line = app.wait_for("the result", lambda: next((s for s in list(app.log) if s.endswith(" failed")), None), 90)
    app.expect(line.endswith(", 0 failed"), "\n".join([s for s in app.log if "FAIL" in s] + [line]))
