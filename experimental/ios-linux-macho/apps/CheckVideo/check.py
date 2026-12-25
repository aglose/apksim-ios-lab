"""Films with the plugin "video": assertions at launch, then layers on the screen. Without the plugin only the refusals are checked, and
APKSIM_TEST_VIDEO=1 insists on it. It is named by APKSIM_IOS_PLUGINS, or is what plugins/video/build.py has made here."""
import os
import re

from apptest import OUT

NAMED = "video" in os.environ.get("APKSIM_IOS_PLUGINS", "")
THERE = NAMED or (OUT / "plugins" / "video" / "apksim-plugin.properties").exists()
ARGS = ("--plugin", "video") if THERE and not NAMED else ()
GAPS = {
    'AVFoundation: pictures in HEVC (the plugin "video" was built without: VIDEO_DECODERS)' if THERE else 'decoders for video and sound (the plugin "video" is not there: PLUGINS.md)'
}
RED, GREEN, BLUE, GREY = (255, 0, 0), (0, 255, 0), (0, 0, 255), (128, 128, 128)


def near(a, b):
    return all(abs(x - y) < 28 for x, y in zip(a, b))


def look(app):
    """What a point of the screen shows, at 2 pixels a point, in one picture of it."""
    _, _, ch, rows = app.pixels()
    return lambda x, y: tuple(rows[y * 2][x * 2 * ch : x * 2 * ch + 3])


def number(app):
    """The film's number on the screen: it lies at (20, 60), 320 x 192."""
    at = look(app)
    return int("".join("1" if at(20 + 40 * i + 20, 60 + 48)[1] > 128 else "0" for i in range(8)), 2)


def check(app):
    if not THERE:
        app.expect(not os.environ.get("APKSIM_TEST_VIDEO"), "the plugin video is not there: plugins/video/build.py")
        app.wait_for("the refusals", lambda: any(line.startswith("NO DECODER") for line in app.log), 60)
        app.expect(not any(line.startswith("FAIL") for line in app.log), app.tail())
        print("CheckVideo: the plugin video is not there; only the refusals were checked")
        return
    app.wait_for("its own checks", lambda: any(line.startswith("DONE") for line in app.log), 240)
    failed = [line for line in app.log if line.startswith("FAIL")]
    app.expect(not failed, "\n".join(failed))

    # Standing films: a picture of the screen waits for theirs, so what it shows is exact.
    for n in (0, 31, 62, 74, 8):
        app.cmd(f"media {film(app)} seek {n / 25 + 0.02}")
        app.expect((got := number(app)) == n, f"the picture is number {got}, not {n}")
    at = look(app)
    for x, want in ((60, RED), (140, GREEN), (220, BLUE), (300, GREY)):
        app.expect(near(at(x, 200), want), f"at {x}: {at(x, 200)}, not {want}")
    # Turned to the right: its lower half is on the left, red at the top.
    for y, want in ((290, RED), (330, GREEN), (370, BLUE), (410, GREY)):
        app.expect(near(at(40, y), want), f"turned, at {y}: {at(40, y)}, not {want}")
    # Of this one only the red and the green count, which fill the layer.
    for x, want in ((140, RED), (200, RED), (220, GREEN), (280, GREEN)):
        app.expect(near(at(x, 280), want), f"cut, at {x}: {at(x, 280)}, not {want}")

    # A film that plays: every picture of the screen has the one of its time, and nobody waits for it to end.
    app.cmd(f"media {film(app)} seek 0")
    app.cmd(f"media {film(app)} play")
    app.settle()
    seen = []
    for _ in range(3):
        seen.append(number(app))
    app.expect(seen == sorted(seen) and seen[-1] > 0, f"pictures {seen}")
    app.wait_for("the end", lambda: "paused" in app.cmd(f"media {film(app)}"), 30)
    app.expect((got := number(app)) == 74, f"at its end it shows number {got}")
    app.keep("films")


def film(app):
    """The number that `media` has for the film in the first layer."""
    return next(int(re.match(r"\d+", p)[0]) for p in app.cmd("media").split("; ") if "numbers.mp4" in p)
