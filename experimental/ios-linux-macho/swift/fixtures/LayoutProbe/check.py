"""LayoutProbe: sizes, bytes and references of the libraries' value types as the compiler that built this app sees them. ../../layouts.txt
is what they have to be; a line that differs is a layout of ours that is wrong. The probe may end at a step that a library cannot do
and goes on behind it at the next start."""
import pathlib

EXPECTED = pathlib.Path(__file__).resolve().parents[2] / "layouts.txt"


def lines(app):
    found = list(app.data.rglob("Documents/layouts.txt"))
    return found[0].read_text().splitlines() if found else []


def check(app):
    app.wait_for("the probe to finish", lambda: lines(app)[-1:] == ["done"], 60)
    got = [x for x in lines(app) if not x.startswith("dropped ")]
    app.expect(not any(x.startswith("ended ") for x in got), "\n".join(x for x in got if x.startswith("ended ")))
    if EXPECTED.exists():
        want = set(EXPECTED.read_text().splitlines())
        wrong = [x for x in got if x.startswith(("type ", "copy ", "value ")) and x not in want]
        app.expect(not wrong, f"{len(wrong)} lines are not in layouts.txt:\n" + "\n".join(wrong[:40]))
