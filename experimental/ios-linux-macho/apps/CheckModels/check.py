"""The app checks itself: Core ML with models that it writes, compiles and runs, and ARKit on a device without support."""
GAPS = {
    "CoreML: a model of kind 502 does not run (502: a program; 610: non-maximum suppression; 2000 and up: Apple's own)",
    "CoreML: a model that Xcode compiled is of a layout that is not public: only one that the app compiles itself (compileModelAtURL:) loads",
    "CoreML: a network's layer of kind 615 does not run",
}


def check(app):
    line = app.wait_for("the result", lambda: next((s for s in app.log if s.endswith(" failed")), None), 60)
    app.expect(line.endswith(", 0 failed"), "\n".join([s for s in app.log if "FAIL" in s] + [line]))
