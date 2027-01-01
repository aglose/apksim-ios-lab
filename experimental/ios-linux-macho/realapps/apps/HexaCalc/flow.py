"""HexaCalc: 10 + 32 is 42 in hexadecimal, which is 66 in decimal and 1000010 in binary. Two "=" at most: after the third it asks for a review."""
import re

HEX, BINARY, DECIMAL = "Hexadecimal Output Label", "Binary Output Label", "Decimal Output Label"


def shown(app, label, text):
    """The display reads so: the keys have digits on them too, so the text alone says nothing."""
    def reads():
        return any(n.id == label and text in (n.text.replace(" ", ""), n.desc.replace(" ", "")) for n in app.nodes())
    for _ in range(20):
        if reads():
            return True
        app.settle()
    return False


def flow(app):
    with app.task("calculate"):
        app.tap("Hexadecimal")
        for key in ("1", "0", "+", "3", "2", "="):
            app.tap(key)
        app.expect(shown(app, HEX, "42"), "42 on the hexadecimal display")

    with app.task("convert", go_on=True):
        app.tap("Decimal")
        app.expect(shown(app, DECIMAL, "66"), "66 on the decimal display")
        app.tap("Binary")
        app.expect(any(n.id == BINARY and re.search(r"0100 ?0010$", n.text or n.desc) for n in app.nodes()), "... 0100 0010 on the binary display")

    with app.task("history", go_on=True):
        app.relaunch()
        app.tap("Hexadecimal")
        app.tap("History Button")
        app.wait_text("Calculation History")
        app.wait_text("10 + 32 = 42")
        app.tap(("Close", "close"))
        app.no_text("Calculation History")

    with app.task("hide-tab"):
        app.relaunch()
        app.tap("Settings")
        app.toggle("Binary")
        app.relaunch()
        app.tap("Settings")
        app.expect(not app.is_on("Binary"), "the switch to be off after the relaunch")
        tabs = [n for n in app.nodes() if "Binary" in (n.text, n.desc) and n.role not in ("UISwitch", "Switch")]
        app.expect(len(tabs) == 1, f"Binary only in the settings and not in the tab bar, not {len(tabs)} times")
