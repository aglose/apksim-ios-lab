"""CheckText: the text view, the pickers and the old alerts."""
import re

ARGS = ["--locale", "en_US", "--timezone", "Europe/Paris"]


def node(app, identifier):
    return next((n for n in app.nodes() if n.id == identifier), None)


def events(app, wanted):
    app.wait_for(f"the callbacks {wanted!r}", lambda: node(app, "events") and node(app, "events").text == wanted)
    app.tap_node(node(app, "events"))


def units(app):
    app.tap_text("Unit")
    done = app.wait_text(re.compile(r"\d+ passed, \d+ failed"), 30).text
    app.expect(done.endswith(" 0 failed") and int(done.split()[0]) > 100,
               done + "\n" + "\n".join(line for line in app.log if "FAIL" in line))


def editor(app):
    app.tap_text("Editor")
    app.tap_node(node(app, "editor"))
    events(app, "should-begin | began")
    app.type("hi")
    events(app, "{0,0}h | at 1,0 | changed | {1,0}i | at 2,0 | changed")
    app.cmd("key ENTER")
    events(app, "{2,0}return | at 3,0 | changed")
    app.type("#")  # refused
    events(app, "{3,0}#")
    app.type("there you are")
    app.tap_node(node(app, "events"))
    app.cmd("key DEL")
    events(app, "{15,1} | at 15,0 | changed")
    app.shot("editor")
    app.cmd("key a ctrl")
    events(app, "at 0,15")
    app.cmd("key c ctrl")
    app.expect(app.cmd("clipboard") == "hi there you ar", app.cmd("clipboard"))
    app.shot("selected")
    app.type("x")
    events(app, "{0,15}x | at 1,0 | changed")
    app.cmd("key v ctrl")
    app.expect(node(app, "editor").text == "xhi\\nthere you ar", node(app, "editor").text)
    app.cmd("key z ctrl")
    app.cmd("key z ctrl")
    app.wait_for("undo", lambda: node(app, "editor").text != "xhi\\nthere you ar")
    app.tap_node(node(app, "events"))
    app.tap_text("Done")
    events(app, "ended")


def composer(app):
    app.tap_text("Composer")
    box = node(app, "composer").rect
    app.expect(box[3] - box[1] in range(70, 76), f"one line is {box}")
    app.tap_node(node(app, "composer"))
    lifted = node(app, "composer").rect
    app.expect(lifted[1] < box[1] - 300, f"above the keyboard: {lifted}, was {box}")
    app.type("a message that takes more than one line")
    high = node(app, "composer").rect
    app.expect(high[3] == lifted[3] and high[1] < lifted[1] - 36, f"it grows upwards: {high}")
    app.shot("composer")
    app.tap_node(node(app, "events"))
    app.cmd("key ENTER")
    app.settle()
    app.expect("send a message that takes more than one line" in node(app, "events").text, node(app, "events").text)
    app.expect(node(app, "composer").rect == lifted, f"small again: {node(app, 'composer').rect}")
    app.cmd("key ESCAPE")


def links(app):
    app.tap_text("Links")
    app.shot("links")
    app.tap_text("terms of use")
    events(app, "link https://example.com/terms terms of use")
    page = node(app, "page").rect
    app.cmd(f"swipe 400 {page[3] - 200} 400 {page[1] + 100} 200")
    app.settle()
    app.shot("links-scrolled")
    app.cmd(f"swipe 400 {page[1] + 100} 400 {page[3] - 200} 200")
    app.settle()
    app.tap_text("the end")  # scrolls to it
    events(app, "link https://example.com/end the end")


def check(app):
    units(app)
    editor(app)
    composer(app)
    links(app)
