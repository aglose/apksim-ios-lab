"""CheckEffects: views with shader effects are there, and stay as they are when a shader cannot run, which a gap says."""
NAMES = ("swapped", "striped", "shifted", "mosaic")
GAPS = {f"SwiftUI the shader {n} as an effect: Metal shaders are not run" for n in NAMES} | {"SwiftUI the shader ramp as a style: Metal shaders are not run"}


def check(app):
    for name in NAMES:
        app.wait_text(name)
    app.tap_text("More")
    app.cmd("settle")
    app.shot("effects")

