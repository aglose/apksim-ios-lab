EXITS = 0


def check(app):
    if "no Metal device" in app.log:  # it has shaders that the runner cannot run, and is told so, as on a device without Metal
        app.expect(any("Metal" in g for g in app.gaps()), app.tail())
    else:
        app.expect("shaders checks passed" in app.log, app.tail())
