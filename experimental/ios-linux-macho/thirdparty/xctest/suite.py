"""What the check.py of a library's own tests has in common: every test passes but those of FAILS, which says why each does not."""
import re


def check(app, at_least, fails=(), seconds=300):
    app.cmd("tap-text Run")
    done = app.wait_for("the last test", lambda: next((s for s in reversed(app.log) if s.startswith("Executed ")), None), seconds)
    failed = {m[1].replace(" ", "/") for s in app.log if (m := re.match(r"Test Case '-\[(.*)\]' failed", s))}
    why = [s for s in app.log if ": error: -[" in s]
    fails = dict(fails)
    new, fixed = failed - set(fails), set(fails) - failed
    print(f"  {app.name}: {done}" + (f" ({len(fails)} known)" if fails else ""))
    app.expect(not new, f"{len(new)} failed: " + "\n    ".join(s for s in why if any(n.replace("/", " ") in s for n in new)))
    app.expect(not fixed, f"pass now, or were not run: {', '.join(sorted(fixed))}")
    app.expect(int(done.split()[1]) >= at_least, f"{done}: there should be {at_least} tests")
