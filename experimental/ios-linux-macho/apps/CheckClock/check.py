"""The date that a test chooses (`--clock`, `clock`): who reads it in C and Objective-C, what comes due, and what must not hang (main.m).
CheckClockSwift has Swift's side and SwiftUI's."""
import datetime
import re
import subprocess
import time

import apptest

ARGS = ["--clock", "freeze 2026-03-14T09:26:53.500Z", "--timezone", "America/New_York", "--permissions", "allow"]
FROZEN = 1773480413500
DAY, SIGNIFICANT, SET = "SAID NSCalendarDayChangedNotification 01", "SAID UIApplicationSignificantTimeChangeNotification 01", "SAID NSSystemClockDidChangeNotification 01"


def lines(app, after, word, count=1, seconds=10):
    """The first `count` lines of the log from `after` on that begin with the word."""
    def there():
        found = [s for s in app.log[after:] if s.startswith(word + " ") or s == word]
        return found if len(found) >= count else None
    return app.wait_for(f"{count} lines of {word}", there, seconds)


def read(app):
    after = len(app.log)
    app.tap_text("Read")
    dates, other, trust = (dict(re.findall(r"(\w+)=(-?\d+)", lines(app, after, w)[0])) for w in ("READ", "ALSO", "TRUST"))
    return ({k: int(v) for k, v in d.items()} for d in (dates, other, trust))


def says(app, command, reply):
    got = app.cmd(command)
    app.expect(got == reply, f"`{command}` answered {got}, not {reply}")


def check(app):
    says(app, "clock", "2026-03-14T09:26:53.500Z (frozen)")
    frozen(app)
    same_picture(app)
    waits(app)
    due(app)
    days(app)
    restart(app)
    running(app)
    words(app)


def frozen(app):
    app.wait_text("Saturday 14 March 2026 05:26:53.500")
    a, was, trust = read(app)
    time.sleep(0.3)
    b, now, _ = read(app)
    want = {k: FROZEN - FROZEN % 1000 if k in ("time", "sqlite") else FROZEN for k in a}
    app.expect(len(a) == 9 and a == b == want, f"every reader tells {want}: {a}, {b}")
    app.expect(all(now[k] - was[k] >= 300 for k in ("uptime", "monotonic", "media", "processinfo")), f"uptime goes on: {was}, {now}")
    app.expect(abs(now["uptime"] - now["monotonic"]) < 1000, f"{now}")
    # A certificate is checked by the machine's own date unless the app names one.
    app.expect(trust["now"] == 1 and trust["then"] == 0 and abs(trust["when"] / 1000 - time.time()) < 60, f"{trust}")


def same_picture(app):
    first = app.screenshot()
    app.relaunch()
    app.wait_text("Saturday 14 March 2026 05:26:53.500")
    app.expect(app.screenshot() == first, "two launches at one frozen date give the same picture")
    app.shot("frozen")


def waits(app):
    after = len(app.log)
    app.tap_text("Wait")  # and `settle` ends
    took = {k: int(v) for k, v in (s.split()[1:] for s in lines(app, after, "TOOK", 13))}
    app.expect(all(280 <= t < 5000 * apptest.SLOW for t in took.values()) and took["request"] >= 990, f"every wait ends in its time: {took}")


def due(app):
    after = len(app.log)
    app.tap_text("Arm")
    lines(app, after, "ARMED")
    app.expect(lines(app, after, "BEAT") == [f"BEAT {FROZEN + 1000000}"], "a timer's fire date while the date stands")
    says(app, "clock advance 16m", "2026-03-14T09:42:53.500Z (frozen)")
    time.sleep(0.3)
    app.expect(not [s for s in app.log[after:] if s.startswith("FIRED")], f"nothing is due after 16 minutes: {app.tail(8)}")
    says(app, "clock advance 44m", "2026-03-14T10:26:53.500Z (frozen)")
    fired = lines(app, after, "FIRED", 11)
    time.sleep(0.3)
    fired = [s[6:] for s in app.log[after:] if s.startswith("FIRED")]
    want = ["timer", f"beat 1 next {FROZEN + 4000000}", "firedate", "perform", "thread", "wall main", "wall global", "source 3", "kevent",
            "notification interval", "notification calendar"]
    app.expect(sorted(fired) == sorted(want), f"what was due once after an hour: {sorted(fired)}, not {sorted(want)}")
    app.expect([s for s in app.log[after:] if s.startswith("SAID")] == [SET, SIGNIFICANT, "SAID delegate"] * 2, app.tail(30))


def said(app, after, *want):
    app.wait_for(f"{want}", lambda: len([s for s in app.log[after:] if s.startswith("SAID")]) >= len(want))
    time.sleep(0.2)
    got = [s for s in app.log[after:] if s.startswith("SAID")]
    app.expect(got == list(want), f"{got}, not {list(want)}")


def days(app):
    # Documented: one notification however many days went by.
    after = len(app.log)
    app.cmd("clock freeze 2026-03-18T03:59:59Z")
    said(app, after, SET, DAY, SIGNIFICANT, "SAID delegate")
    after = len(app.log)
    app.cmd("clock advance 999ms")
    said(app, after, SET, SIGNIFICANT, "SAID delegate")
    after = len(app.log)
    says(app, "clock run", "2026-03-18T03:59:59.999Z (set)")  # and midnight comes by itself
    said(app, after, DAY, SIGNIFICANT, "SAID delegate")
    # The end of daylight saving time.
    after = len(app.log)
    app.cmd("clock 2026-11-01T05:59:58Z")
    said(app, after, SET, DAY, SIGNIFICANT, "SAID delegate", SIGNIFICANT, "SAID delegate")
    # Documented: an app that is not in the foreground hears of the last change when it is again.
    app.cmd("home")
    after = len(app.log)
    app.cmd("clock 2026-11-02T12:00:00Z")
    app.cmd("clock 2026-11-03T12:00:00Z")
    said(app, after, SET, DAY, SET, DAY)
    app.cmd("resume")
    said(app, after, SET, DAY, SET, DAY, SIGNIFICANT, "SAID delegate")


def restart(app):
    app.cmd("clock freeze 2027-01-01T04:59:30+00:00")
    app.cmd("restart")
    app.settle(20000)
    says(app, "clock", "2027-01-01T04:59:30Z (frozen)")
    app.wait_text("Thursday 31 December 2026 23:59:30.000")
    dates, _, _ = read(app)
    app.expect(set(dates.values()) == {1798779570000}, f"{dates}")
    app.cmd("clock 2027-01-01T04:59:30Z")
    app.cmd("restart")
    app.settle(20000)
    app.expect(re.fullmatch(r"2027-01-01T(04:59:[345]|05:0[0-4]:).*Z \(set\)", app.cmd("clock")), app.cmd("clock"))


def running(app):
    app.cmd("clock 2030-06-01T12:00:00.250+02:00")
    a, was, _ = read(app)
    time.sleep(0.5)
    b, now, _ = read(app)
    app.expect(a["nsdate"] >= 1906538400250 and a["nsdate"] - 1906538400250 < 30000 * apptest.SLOW, f"it goes on from there: {a}")
    app.expect(abs((b["nsdate"] - a["nsdate"]) - (now["uptime"] - was["uptime"])) <= 100, f"as fast as the uptime: {a}, {b}, {was}, {now}")
    app.expect(abs(b["nsdate"] - b["gettimeofday"]) < 1000 and abs(now["boot"] + now["uptime"] - b["nsdate"]) < 2000, f"{b}, {now}")
    app.cmd(f"clock {FROZEN}")
    app.expect(read(app).__next__()["nsdate"] // 60000 == FROZEN // 60000, "milliseconds since 1970, and back in time")
    got = app.cmd("clock real")
    app.expect(got.endswith("Z (real)"), got)
    app.expect(abs(datetime.datetime.fromisoformat(got.split()[0][:19] + "+00:00").timestamp() - time.time()) < 5, got)
    app.expect(abs(read(app).__next__()["time"] / 1000 - time.time()) < 5, "the machine's own date again")


def words(app):
    app.cmd("clock freeze 2026-03-14T09:26Z")
    for wrong in ("tomorrow", "2026-03-14", "2026-03-14T09:26:53", "2026-02-30T00:00:00Z", "2026-03-14T24:00:00Z", "1969-12-31T23:59:59Z", "2100-01-02T00:00:00Z", "999999999999999999",
                  "advance", "advance 5 m", "advance -5m", "advance 5w", "advance 99999d", "freeze now", "run 5", "real now", "2026-03-14T09:26:53.Z"):
        got = app.raw(f"clock {wrong}")
        app.expect(got.startswith("error: usage: clock "), f"`clock {wrong}` answered {got}")
    says(app, "clock", "2026-03-14T09:26:00Z (frozen)")
    says(app, "clock advance 1d2h3m4s5ms", "2026-03-15T11:29:04.005Z (frozen)")
    says(app, "clock advance 995", "2026-03-15T11:29:05Z (frozen)")
    r = subprocess.run([apptest.RUNNER, "--clock", "noon", app.ipa], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    app.expect(r.returncode == 2 and "--clock: usage: clock" in r.stdout, f"{r.returncode} {r.stdout}")
