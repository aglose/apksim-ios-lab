"""The life cycle of an app with a scene manifest. States are checked where they are certain: active and in the background."""
import time


def printed(app, start=0):
    return [l.split("ev: ", 1)[1] for l in app.log[start:] if "ev: " in l]


def after(app, command):
    start = len(app.log)
    app.cmd(command)
    time.sleep(0.3)
    return printed(app, start)


def check(app):
    app.wait_text("A scene")
    app.settle()
    launch = [e for e in printed(app) if not e.startswith("note")]
    app.expect(launch == [
        "app.didFinish url=0", "app.configuration UIWindowSceneSessionRoleApplication Default Configuration",
        "scene.connect size=393x852 urls=0", "windows=1 scenes=1 mine=1 delegate=1",
        "scene.foreground", "scene.active state=0"], f"launch: {launch}")
    notes = [e for e in printed(app) if e.startswith("note")]
    app.expect(sorted(notes) == ["note UIApplicationDidBecomeActiveNotification", "note UISceneDidActivateNotification"],
               f"notifications of the launch: {notes}")
    home = after(app, "home")
    app.expect([e for e in home if e.startswith(("scene", "app"))] == ["scene.resign", "scene.background state=2"],
               f"home: {home}")
    app.expect(sum(e.startswith("note") for e in home) == 2, f"notifications of home: {home}")
    back = [e for e in after(app, "resume") if not e.startswith("note")]
    app.expect(back == ["scene.foreground", "scene.active state=0"], f"resume: {back}")
    opened = after(app, "open checkscenes://page/1")
    app.expect(opened == ["scene.open checkscenes://page/1"], f"a URL: {opened}")
    turned = [e for e in after(app, "rotate left") if e.startswith("scene")]
    app.expect(turned == ["scene.turned 1 to 3, 852x393"], f"rotate: {turned}")
    app.cmd("rotate portrait")
