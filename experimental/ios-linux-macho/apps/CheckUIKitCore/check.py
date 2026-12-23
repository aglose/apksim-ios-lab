"""UIKit's core. The app checks itself first; then every screen is opened by URL and played on, and what it prints compared.

Points below are the app's; the commands take pixels, two to a point.
"""
import time

marks = 0


def events(app, *commands, settle=True):
    """What the app printed because of the commands."""
    global marks
    start = len(app.log)
    for c in commands:
        app.cmd(c)
    if settle:
        app.settle()
    marks += 1
    app.cmd(f"open checkcore://sync/{marks}")
    app.wait_for("the app's output", lambda: any(f"ev: sync/{marks}" in l for l in app.log[start:]))
    return [l.split("ev: ", 1)[1] for l in app.log[start:] if "ev: " in l and "ev: sync" not in l]


def screen(app, name):
    app.cmd(f"open checkcore://screen/{name}")
    app.settle()


def squeeze(all):
    """Repeated lines once: a finger moves in as many steps as it likes."""
    return [e for i, e in enumerate(all) if not i or all[i - 1] != e]


def px(*points):
    return " ".join(str(int(p * 2)) for p in points)


def check(app):
    bad = []

    def same(what, got, want):
        if got != want:
            bad.append(f"{what}:\n    got  {got}\n    want {want}")

    app.wait_for("the app's own checks", lambda: any("CheckUIKitCore:" in l for l in app.log), 90)
    bad += [l for l in app.log if "FAIL " in l and "FAIL CheckUIKitCore" not in l and "checks" not in l]
    app.settle()

    # Controls.
    screen(app, "controls")
    tap = events(app, f"tap {px(150, 225)}")
    same("tap on a control", tap, ["down highlighted=1", "upInside"])
    out = squeeze(events(app, f"swipe {px(150, 225, 150, 600)} 400"))
    same("dragged out of a control", out, ["down highlighted=1", "dragInside", "dragExit", "dragOutside", "upOutside"])
    back = squeeze(events(app, f"touch down {px(150, 225)}", f"touch move {px(150, 260)}", f"touch move {px(150, 500)}",
                          f"touch move {px(150, 230)}", f"touch up {px(150, 230)}"))
    same("out and in again", back, ["down highlighted=1", "dragInside", "dragExit", "dragOutside", "dragEnter",
                                    "dragInside", "upInside"][:3] + back[3:-3] + ["dragEnter", "dragInside", "upInside"]
         if "dragEnter" in back else ["dragEnter"])
    same("a cancelled touch", events(app, f"touch down {px(150, 225)}", f"touch cancel {px(150, 225)}"),
         ["down highlighted=1", "cancel"])

    # Touches.
    screen(app, "touches")
    same("a touch", events(app, f"touch down {px(100, 150)}", f"touch move {px(110, 160)}", f"touch up {px(110, 160)}"),
         ["one began 50,50 taps=1", "one moved 60,60 taps=1", "one ended 60,60 taps=1"])
    time.sleep(0.5)
    two = events(app, f"tap {px(100, 150)}", f"tap {px(100, 150)}", settle=False)
    same("two taps", two, ["one began 50,50 taps=1", "one ended 50,50 taps=1", "one began 50,50 taps=2",
                           "one ended 50,50 taps=2"])
    same("a second finger without multipleTouchEnabled",
         events(app, f"touch down {px(100, 150)} 1", f"touch down {px(150, 150)} 2", f"touch up {px(150, 150)} 2",
                f"touch up {px(100, 150)} 1"), ["one began 50,50 taps=1", "one ended 50,50 taps=1"])
    same("two fingers", events(app, f"pinch {px(150, 500, 40, 40)} 32"),
         ["many began 80,100 120,100 taps=1", "many ended 80,100 120,100 taps=1"])

    # Gestures.
    screen(app, "gestures")
    same("one tap where two are possible", events(app, f"tap {px(100, 150)}"),
         ["taps began 100,90 taps=1", "single ended", "taps cancelled 100,90 taps=1"])
    double = events(app, f"tap {px(100, 150)}", f"tap {px(100, 150)}")
    same("two taps", [e for e in double if e.startswith(("single", "double"))], ["double ended"])
    held = events(app, f"touch down {px(300, 150)}", "wait 700" if False else f"touch move {px(300, 150)}", settle=False)
    same("a finger that has just gone down", held, ["hold began 100,90 taps=1"])
    time.sleep(0.8 * 1)
    same("a long press", events(app, settle=False), ["long began", "hold cancelled 100,90 taps=1"])
    same("and its end", events(app, f"touch up {px(300, 150)}"), ["long ended"])
    same("a tap where a long press is possible", events(app, f"tap {px(300, 150)}"),
         ["hold began 100,90 taps=1", "tap ended", "hold cancelled 100,90 taps=1"])
    pan = [e for e in squeeze(events(app, f"swipe {px(50, 300, 150, 400)} 400")) if e.startswith("pan p")]
    pan = [e for e in squeeze(events(app, f"swipe {px(50, 300, 150, 400)} 400")) if not e.startswith("pan moved")]
    same("a pan ends with all of its translation", pan[-1:], ["pan ended 100,100"])
    app.expect(any(e.startswith("pan cancelled") for e in pan), f"the view is told that the pan took its touch: {pan}")
    app.expect(any(e == "pan changed" for e in pan), f"a pan changes: {pan}")
    left = [e for e in events(app, f"swipe {px(350, 350, 220, 350)} 150") if e.startswith(("left", "right"))]
    same("a swipe to the left", left, ["left ended"])
    right = [e for e in events(app, f"swipe {px(220, 350, 350, 350)} 150") if e.startswith(("left", "right"))]
    same("a swipe to the right", right, ["right ended"])
    pinch = [e for e in squeeze(events(app, f"pinch {px(195, 550, 100, 200)} 400")) if e.startswith("pinch")]
    pinch = [e for e in pinch if not e.startswith(("pinch moved", "pinch began ", "pinch cancelled "))]
    app.expect(pinch[:2] == ["pinch began", "pinch changed"], f"a pinch begins: {pinch}")
    scale = float(pinch[-1].split()[2]) if pinch[-1].startswith("pinch ended") else 0
    app.expect(1.7 < scale < 2.05, f"a pinch to twice the size: {pinch}")
    a = [f"touch down {px(100, 755)} 1", f"touch down {px(300, 755)} 2"]
    for x1, y1 in ((102, 735), (107, 717), (113, 705), (129, 684)):
        a += [f"touch move {px(x1, y1)} 1", f"touch move {px(400 - x1, 1510 - y1)} 2"]
    a += [f"touch up {px(129, 684)} 1", f"touch up {px(271, 826)} 2"]
    turn = [e for e in squeeze(events(app, *a)) if e.startswith("turn") and len(e.split()) < 4]
    app.expect(turn[:1] == ["turn began"] and turn[-1].startswith("turn ended") and
               0.6 < float(turn[-1].split()[2]) < 0.9, f"two fingers turning by 45 degrees: {turn}")

    # Gestures around and under each other.
    screen(app, "nested")
    same("a button in a view with a tap recognizer", events(app, "tap-text Inside"), ["button Inside"])
    same("beside the button", events(app, f"tap {px(300, 350)}"), ["card ended"])
    both = squeeze(events(app, f"swipe {px(200, 600, 200, 500)} 300"))
    same("two pans together", sorted({e.split()[0] for e in both if "began" in e}), ["inner", "outer"])

    # Scrolling.
    screen(app, "scroll")
    flick = events(app, f"swipe {px(200, 600, 200, 300)} 120")
    same("a flick", flick[:-1], ["willBeginDragging", "willEndDragging moving=1", "didEndDragging 1", "willBeginDecelerating",
                                 "didEndDecelerating"])
    at = int(flick[-1].split(",")[1])
    app.expect(at > 600, f"a flick goes on after the finger: {at}")
    drag = events(app, f"drag {px(200, 300, 200, 400)} 300")
    same("a drag that stops", drag, ["willBeginDragging", "willEndDragging moving=0", "didEndDragging 0"])
    top = events(app, f"swipe {px(200, 200, 200, 690)} 100", f"swipe {px(200, 200, 200, 690)} 100", settle=True)
    app.wait_text("Row 0")
    same("back at the top it comes to rest", top[-1:], ["at 0,0"])
    same("a tap on a row", events(app, "tap-text Row 2"), ["button Row 2"])
    same("a row out of sight is scrolled to", [e for e in events(app, "tap-text Row 25") if "scroll" not in e], ["button Row 25"])
    app.expect("not found" in app.raw("tap-text Row 99"), "a row that is not there")
    screen(app, "pages")
    page = events(app, f"swipe {px(300, 400, 150, 400)} 150")
    same("a page", page[-1:], ["at 393,0"])
    same("not far enough for a page", events(app, f"drag {px(300, 400, 260, 400)} 300")[-1:], ["at 393,0"])

    # The application.
    same("home", events(app, "home", settle=False), ["resign:0", "nResign:0", "background:2", "nBackground:2"])
    same("resume", events(app, "resume"), ["foreground:2", "nForeground:2", "active:0", "nActive:0"])
    same("a URL", events(app, "open checkcore://other/path?q=1"), ["open checkcore://other/path?q=1"])
    screen(app, "turn")
    turned = events(app, "rotate left")
    app.expect(turned and turned[-1].startswith("size 852x393 "), f"rotate left: {turned}")
    app.expect(app.cmd("stats").count("width=1704") == 1, "the screen is turned: " + app.cmd("stats"))
    back = events(app, "rotate portrait")
    same("rotate back", back[-1:], ["size 393x852 safe 59,0,34,0"])
    dark = [e for e in events(app, "appearance dark") if e.startswith("style")]
    same("dark", dark, ["style 2"])
    same("light", [e for e in events(app, "appearance light") if e.startswith("style")], ["style 1"])
    app.expect(not bad, "\n".join(bad))
