"""What a flow.py gets as `app`: README.md describes it for those who write flows, and run.py makes it.

It uses only control commands that the Linux runner and the coresim backend both answer (docs/internals/ios-protocol.md), and it taps with
touches at places that `nodes` gives, on both, rather than with `tap-text`, which activates SwiftUI's elements without a touch on coresim.
"""
import contextlib
import os
import re
import socket
import subprocess
import threading
import time
from collections import namedtuple

Node = namedtuple("Node", "text desc hint id role rect flags")
# These name themselves after what they contain or have selected, so their middle is not the place of that text.
CONTAINERS = ("UISegmentedControl", "UINavigationBar", "UITabBar", "UIToolbar", "UISearchBar")
TYPED = str.maketrans({"\u2019": "'", "\u2018": "'", "\u201c": '"', "\u201d": '"', "\u00a0": " ", "\u202f": " ", "\u2011": "-"})
ASSERTIONS = {"wait_text", "no_text", "expect", "above"}


def switch_state(text):
    """Whether `on`, `1` or `Wi-Fi (1)` says on, or None: `Location` ends like one, and is none."""
    m = re.fullmatch(r"(?:.*\()?(0|1|on|off)\)?", text, re.I | re.S)
    return m[1].lower() in ("1", "on") if m and ("(" in text) == text.endswith(")") else None


class Failure(Exception):
    """A task failed: the app did not do what the flow says that it does."""


class Faulty(Exception):
    """The flow is wrong, whatever the app does."""


class Ended(Failure):
    """The app or its runner is gone."""


def plain(s):
    return re.sub(r"\s+", " ", s.translate(TYPED)).strip()


def parse_nodes(reply):
    out = []
    for part in re.findall(r'(?:[^";]|"(?:[^"\\]|\\.)*"|;(?! ))+', reply):  # parted by "; ", which texts may hold too
        m = re.search(r"\[(-?\d+),(-?\d+),(-?\d+),(-?\d+)\]((?: [a-z-]+(?= ))*)", part)
        if not m:
            continue
        fields = {k: re.sub(r"\\(.)", lambda e: "\n" if e[1] == "n" else e[1], v) for k, v in re.findall(r'(\w+)="((?:[^"\\]|\\.)*)"', part)}
        out.append(Node(*(plain(fields.get(k, "")) for k in ("text", "desc", "hint", "id", "role")), tuple(map(int, m.groups()[:4])), set(m[5].split())))
    return out


def names(n):
    """All by which a node can be meant: its texts as a whole and, of a row that reads `Milk, 2 bottles`, each part."""
    for t in (n.text, n.desc, n.hint, n.id):
        if t:
            yield t
            if t.endswith(")") and " (" in t:  # a label with its value behind it, as the Linux runner writes it
                yield t[:t.rindex(" (")]
            if ", " in t:
                yield from t.split(", ")


def matches(n, what):
    if isinstance(what, (tuple, list)):
        return any(matches(n, w) for w in what)
    if hasattr(what, "search"):
        return any(what.search(t) for t in (n.text, n.desc, n.hint, n.id) if t)
    return plain(what) in names(n)


def overlap(a, b):
    """Whether the middle of one is in the other: a button and the text in it are one thing."""
    def inside(p, q):
        x, y = (p[0] + p[2]) / 2, (p[1] + p[3]) / 2
        return q[0] <= x <= q[2] and q[1] <= y <= q[3]
    return inside(a, b) or inside(b, a)


def said(what):
    return " or ".join(map(said, what)) if isinstance(what, (tuple, list)) else f"/{what.pattern}/" if hasattr(what, "pattern") else repr(what)


class Channel:
    """The runner's process and its control connection."""

    def __init__(self, command, log, start_seconds, env=None):
        self.log, self.lines, self.port, self.silent, up = log, [], None, False, threading.Event()
        self.proc = subprocess.Popen(list(map(str, command)), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
                                     env={**os.environ, **(env or {})})

        def read():
            with open(log, "a", encoding="utf-8") as f:
                for line in self.proc.stdout:
                    self.lines.append(line.rstrip("\n"))
                    f.write(line)
                    f.flush()
                    if not self.port and (m := re.search(r"\[apksim\] control port (\d+)", line)):
                        self.port = int(m[1])
                        up.set()
            up.set()
        self.reader = threading.Thread(target=read, daemon=True)
        self.reader.start()
        up.wait(start_seconds)
        if not self.port:
            code = self.proc.poll()
            self.close()
            raise Ended((f"the runner ended with status {code} before the app was up" if code is not None else f"the app was not up after {start_seconds} s")
                        + ": " + self.last_words())
        try:  # the port is there before the app's own code runs, which may end it all
            self.sock = socket.create_connection(("127.0.0.1", self.port), timeout=30)
        except OSError as e:
            with contextlib.suppress(subprocess.TimeoutExpired):
                self.proc.wait(10)
            code = self.proc.poll()
            self.close()
            self.reader.join(2)
            raise Ended(f"the app ended (status {code}) while it started, {e}: {self.last_words()}")
        self.file = self.sock.makefile("rw", encoding="utf-8", newline="\n")

    def last_words(self):
        said = [x for x in self.lines if "error" in x.lower() or "exit " in x or "fatal" in x.lower() or "exception" in x.lower()]
        return " | ".join((said or self.lines)[-3:])[:600]

    def send(self, line, seconds):
        if self.silent:  # its answer could come now, and be taken for the one to this
            raise Ended("the app does not answer any more")
        try:
            self.sock.settimeout(seconds)
            self.file.write(line + "\n")
            self.file.flush()
            reply = self.file.readline()
        except TimeoutError:
            self.silent = True
            raise Ended(f"no answer to `{line}` in {seconds:.0f} s")
        except OSError as e:
            reply = ""
            self.lines.append(f"(control channel: {e})")
        if not reply:
            with contextlib.suppress(subprocess.TimeoutExpired):
                self.proc.wait(10)
            self.reader.join(2)
            raise Ended(f"the app ended (status {self.proc.poll()}) during `{line}`: {self.last_words()}")
        return reply.rstrip("\n")

    def close(self, seconds=5):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(seconds)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()


class App:
    """The methods without an underscore are for flows. `slow` multiplies every wait; `keep(name, png_path)` takes a picture."""

    def __init__(self, channel, tasks, shots, slow=1.0, limit=600.0):
        self._channel, self._tasks, self._shots, self._slow = channel, tasks, shots, slow
        self._end = time.monotonic() + limit
        self._limit = limit
        self._results = {}
        self._now = None     # the task we are in
        self._last = None    # what the flow called last: a task has to end in an assertion
        self._size = None
        self._fit = (1.0, 0, 0)  # the scale and the margins of a window smaller than the screen
        self._pictures = []

    # ---- Tasks ----
    @contextlib.contextmanager
    def task(self, id, go_on=False):
        if self._now:
            raise Faulty(f"task {id!r} is inside of {self._now!r}")
        if id not in self._tasks:
            raise Faulty(f"app.json has no task {id!r}")
        if id in self._results:
            raise Faulty(f"task {id!r} is there twice")
        self._now, self._last, began = id, None, time.monotonic()
        result = self._results[id] = {"status": "fail", "reason": "", "screen": [], "shot": None, "seconds": 0.0}
        try:
            yield self
            if self._last not in ASSERTIONS:
                raise Faulty(f"task {id!r} does not end in an assertion ({', '.join(sorted(ASSERTIONS))})")
            result["status"] = "pass"
            result["shot"] = self._picture(f"{id}")
        except Exception as e:
            result["reason"] = (str(e) if isinstance(e, (Failure, Faulty)) else f"{type(e).__name__}: {e}")[:1500]
            result["faulty_flow"] = not isinstance(e, Failure)
            if not isinstance(e, Ended):
                result["screen"] = self._screen()
                result["shot"] = self._picture(f"{id}-failed")
            if not go_on or not isinstance(e, Failure) or isinstance(e, Ended):  # without an app there is nothing to go on with
                raise
        finally:
            result["seconds"] = round(time.monotonic() - began, 1)
            self._now = None

    # ---- Looking ----
    def nodes(self):
        """What is on the screen, in the order that the app draws it."""
        w, h = self._screen_size()
        end = time.monotonic() + 10 * self._slow
        while (reply := self._cmd("nodes", ok_errors=True)).startswith(("error", "unknown command")):  # a busy app, and no empty screen
            if time.monotonic() > end:
                raise Failure(f"the screen cannot be read: {reply[:300]}")
            time.sleep(0.3)
        return [n for n in parse_nodes(reply) if "offscreen" not in n.flags and n.rect[2] > 0 and n.rect[3] > 0 and n.rect[0] < w and n.rect[1] < h
                and n.rect[2] > n.rect[0] and n.rect[3] > n.rect[1]]

    def find(self, what):
        """All places on the screen that `what` means, each once, the ones to touch first."""
        def rank(n):
            if n.role in CONTAINERS or n.role == "Header":
                return 2
            return 0 if n.flags & {"clickable", "field", "password-field"} or n.role in ("Button", "Link", "Switch", "EditText") else 1
        found = []
        for n in sorted((n for n in self.nodes() if matches(n, what)), key=rank):
            if not any(overlap(n.rect, f.rect) for f in found):
                found.append(n)
        return found

    def has(self, what):
        return bool(self.find(what))

    def count(self, what):
        return len(self.find(what))

    def texts(self):
        return [t for n in self.nodes() for t in (n.text, n.desc) if t]

    def is_on(self, what):
        """The state of a switch: the one that is called so, or the one in the same row as that text."""
        nodes = self.nodes()
        named = [n for n in nodes if matches(n, what)]
        for n in named:
            for t in (n.desc, n.text if "Switch" in n.role else ""):
                if (on := switch_state(t)) is not None:
                    return on
        for n in named:
            for s in nodes:
                if "Switch" in s.role and s.rect[1] < (n.rect[1] + n.rect[3]) / 2 < s.rect[3] and (on := switch_state(s.desc or s.text)) is not None:
                    return on
        raise Failure(f"no switch {said(what)}")

    # ---- Assertions ----
    def wait_text(self, what, seconds=10):
        self._last = "wait_text"
        return self._wait(f"{said(what)} did not appear", lambda: self.find(what), seconds)[0]

    def no_text(self, what, seconds=10):
        """It went away and stays away for a moment: a screen that is not there yet is no proof."""
        self._last = "no_text"
        self._wait(f"{said(what)} is still there", lambda: not self.find(what), seconds)
        self._pause(0.5)
        if not self.nodes():
            raise Failure("nothing at all is on the screen")
        if self.find(what):
            raise Failure(f"{said(what)} came back")

    def expect(self, ok, what):
        self._last = "expect"
        if not ok:
            raise Failure(f"expected {what}")

    def above(self, first, second):
        """`first` is higher on the screen than `second`: the order of a list."""
        self._last = "above"
        a, b = (self._wait(f"{said(w)} did not appear", lambda w=w: self.find(w), 10)[0] for w in (first, second))
        if a.rect[1] >= b.rect[1]:
            raise Failure(f"{said(first)} is not above {said(second)}")

    # ---- Touching ----
    def tap(self, what, nth=0, seconds=10):
        """Waits for it and touches its middle. nth: which one of several (-1: the last, which is the one of a sheet over others)."""
        self._last = "tap"
        self._tap_at(*self._place(what, nth, seconds))

    def toggle(self, what):
        """Touches the switch of that row, which is at its end, and waits until it has changed."""
        self._last = "toggle"
        before = self.is_on(what)
        w, _ = self._screen_size()
        n = self._wait(f"{said(what)} did not appear", lambda: self.find(what), 10)[0]
        y = (n.rect[1] + n.rect[3]) / 2
        switch = next((s for s in self.nodes() if "Switch" in s.role and s.rect[1] < y < s.rect[3]), None)
        if switch and switch.rect[2] - switch.rect[0] < w / 3:
            self._tap_at((switch.rect[0] + switch.rect[2]) / 2, (switch.rect[1] + switch.rect[3]) / 2)
        else:  # the element is the whole row
            self._tap_at(n.rect[2] - w * 0.08, y)
        self._wait(f"the switch {said(what)} did not change", lambda: self.is_on(what) != before, 5)

    def long_press(self, what, nth=0, ms=1000):
        self._last = "long_press"
        x, y = self._place(what, nth, 10)
        self._cmd(f"touch down {self._xy(x, y)}")
        time.sleep(ms / 1000)
        self._cmd(f"touch up {self._xy(x, y)}")
        self._settle()

    def swipe(self, direction, on=None, full=False):
        """Of the whole screen; `on` a row: along it, and only so far that its actions show (`full`: all the way)."""
        self._last = "swipe"
        w, h = self._screen_size()
        if on is not None:
            _, y = self._place(on, 0, 10)
            a, b = (0.9, 0.1) if full else (0.8, 0.45)
            if direction not in ("left", "right"):
                raise Faulty("a row is swiped to the left or to the right")
            a, b = (a, b) if direction == "left" else (1 - a, 1 - b)
            self._cmd(f"drag {self._xy(w * a, y)} {self._xy(w * b, y)} 350")
        else:
            ends = {"up": (.5, .7, .5, .35), "down": (.5, .35, .5, .7), "left": (.85, .5, .15, .5), "right": (.15, .5, .85, .5)}
            if direction not in ends:
                raise Faulty(f"swipe {direction!r}: up, down, left or right")
            a, b, c, d = ends[direction]
            self._cmd(f"swipe {self._xy(w * a, h * b)} {self._xy(w * c, h * d)} 300")
        self._settle()

    def scroll_to(self, what, direction="up", tries=12):
        """Swipes that way until it is there and not at the very edge, where bars cover it."""
        self._last = "scroll_to"
        w, h = self._screen_size()
        a, b = (.68, .42) if direction == "up" else (.42, .68)
        before, still = None, 0
        for _ in range(tries):
            found = self.find(what)
            if found and h * .14 < (found[0].rect[1] + found[0].rect[3]) / 2 < h * .78:
                return
            now = [(n.text, n.desc, n.rect) for n in self.nodes()]
            still = still + 1 if now == before else 0
            if still == 2:  # the end. One swipe alone may have begun on a control that takes it, a segmented one say: the second begins elsewhere
                if found:
                    return
                break
            before = now
            up = .12 if still else 0
            self._cmd(f"drag {self._xy(w / 2, h * (a - up))} {self._xy(w / 2, h * (b - up))} 350")
            self._settle()
        raise Failure(f"{said(what)} did not appear by scrolling {direction}")

    def back(self):
        """The button at the start of the navigation bar, as every app has it there."""
        self._last = "back"
        w, h = self._screen_size()

        def button():
            bar = [n for n in self.nodes() if n.role in ("Button", "_UIButtonBarButton", "BackButton", "UIButton") and n.rect[0] < w * .15
                   and n.rect[2] < w * .6 and h * .03 < (n.rect[1] + n.rect[3]) / 2 < h * .16]
            return bar[:1]
        n = self._wait("there is no back button", button, 10)[0]
        self._tap_at((n.rect[0] + n.rect[2]) / 2, (n.rect[1] + n.rect[3]) / 2)

    # ---- Typing ----
    def type(self, text, into=None):
        """Into the field that has the focus, or that is called `into` (by its label, its placeholder or what is in it)."""
        if into is not None:
            self.tap(into)
        self._last = "type"
        if "\n" in text:
            raise Faulty('a line ends with key("ENTER")')
        self._cmd(f"type {text}")
        self._settle()

    def replace(self, field, text):
        """Selects all that is in the field and types over it."""
        self.tap(field)
        self._last = "replace"
        self._cmd("key A 1 meta")
        self._cmd(f"type {text}")
        self._settle()

    def key(self, name, times=1):
        """ENTER, DEL, TAB, ESCAPE, SPACE."""
        self._last = "key"
        self._cmd(f"key {name} {times}")
        self._settle()

    # ---- The app ----
    def relaunch(self):
        """Leaves the app as a user does, ends it and starts it again. Its data stay."""
        self._last = "relaunch"
        self._cmd("home")
        time.sleep(1.5)
        self._cmd("restart", seconds=180)
        self._settle()

    def shot(self, name):
        self._pictures.append(self._picture(name))

    def settle(self):
        self._settle()

    # ---- Inside ----
    def _cmd(self, line, seconds=60, ok_errors=False):
        left = self._end - time.monotonic()
        if left <= 0:
            raise Ended(f"the flow took longer than {self._limit:.0f} s")
        reply = self._channel.send(line, max(1.0, min(seconds * max(1.0, self._slow), left + 5)))
        if not ok_errors and reply.startswith(("error", "unknown command", "not found")):
            raise Failure(f"`{line}` answered: {reply[:400]}")
        return reply

    def _screen_size(self):
        """The size that `nodes` has its places in: the window's, which is not the screen's when the app names no launch screen. iOS then shows it scaled up
        from that of an old iPhone, in the middle, and a touch has to go where the thing is seen (`_xy`)."""
        if self._size:
            return self._size
        m = re.match(r"(\d+)x(\d+)", self._cmd("display"))
        w, h = int(m[1]), int(m[2])
        nodes = parse_nodes(self._cmd("nodes", ok_errors=True))
        window = next((n.rect[2:] for n in nodes if n.role == "UIWindow" and n.rect[:2] == (0, 0) and n.rect[2] > 0 and n.rect[3] > 0), (w, h))
        scale = min(w / window[0], h / window[1])
        if scale < 1.02:  # the whole screen
            window, scale = (w, h), 1.0
        if nodes:
            self._size, self._fit = window, (scale, (w - window[0] * scale) / 2, (h - window[1] * scale) / 2)
        return window

    def _xy(self, x, y):
        """A place as `nodes` has it, as the words for a touch there."""
        self._screen_size()
        scale, left, top = self._fit
        return f"{round(x * scale + left)} {round(y * scale + top)}"

    def _settle(self):
        # A screen that never stands still (a clock, a spinner) is no failure: what the flow waits for next decides.
        self._cmd(f"settle {int(6000 * self._slow)}", ok_errors=True)

    def _pause(self, seconds):
        time.sleep(seconds * self._slow)

    def _wait(self, what, f, seconds):
        end = time.monotonic() + seconds * self._slow
        while True:
            if v := f():
                return v
            if time.monotonic() > end:
                raise Failure(f"{what} in {seconds} s")
            time.sleep(0.15)

    def _place(self, what, nth, seconds):
        def there():
            found = self.find(what)
            return found if len(found) > (nth if nth >= 0 else -nth - 1) else None
        self._wait(f"{said(what)}{f' number {nth}' if nth else ''} did not appear", there, seconds)
        self._settle()  # what is still on its way in takes no touch
        n = self._wait(f"{said(what)} went away again", there, 5)[nth]
        w, h = self._screen_size()
        if "clickable" not in n.flags:  # a row that is named for the one control in it, which is at its end: a touch in the middle would miss that
            inside = [c for c in self.nodes() if "clickable" in c.flags and n.rect[0] <= c.rect[0] and n.rect[1] <= c.rect[1] and c.rect[2] <= n.rect[2]
                      and c.rect[3] <= n.rect[3]]
            n = inside[0] if len(inside) == 1 else n
        l, t, r, b = max(0, n.rect[0]), max(0, n.rect[1]), min(w, n.rect[2]), min(h, n.rect[3])
        return (l + r) // 2, (t + b) // 2

    def _tap_at(self, x, y):
        self._cmd(f"tap {self._xy(x, y)}")
        self._settle()

    def _screen(self):
        try:
            return list(dict.fromkeys(self.texts()))[:80]
        except Failure:
            return []

    def _picture(self, name):
        path = os.path.join(self._shots, re.sub(r"[^\w.-]+", "-", name) + ".png")
        try:
            self._cmd(f"shot {path}")
            with open(path[:-4] + ".nodes.txt", "w", encoding="utf-8") as f:
                f.write(self._cmd("nodes", ok_errors=True).replace("] ; ", "] \n").replace('" ; ', '"\n') + "\n")
            return os.path.basename(path) if os.path.exists(path) else None
        except Failure:
            return None
