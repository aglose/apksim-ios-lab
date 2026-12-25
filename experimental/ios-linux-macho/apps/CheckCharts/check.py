"""Charts as an app uses it: each page is opened by its name, and what is drawn is measured in pixels, 2 for a point."""
import re
import time

GAPS = {"Charts: AnnotationOverflowResolution.Strategy.padScale"}
BLUE, RED, GREEN, ORANGE = (0, 122, 255), (255, 59, 48), (52, 199, 89), (255, 149, 0)
DARK = {"blue": (10, 132, 255), "green": (48, 209, 88)}


def page(app, name):
    app.cmd("open checkcharts://" + name)
    app.settle()
    app.wait_text("page " + name)
    app.shot(name)


def marks(app):
    """The marks of a page as VoiceOver finds them: (label, value, rectangle)."""
    return [(n.text, n.desc, n.rect) for n in app.nodes() if n.role == "UIAccessibilityElement"]


def texts(app, inside=None):
    return [n.text for n in app.nodes() if n.role == "StaticText" and (not inside or (inside[0] <= n.rect[1] < inside[1])) and not n.text.startswith("page ")]


def near(a, b, by=8):
    return all(abs(x - y) <= by for x, y in zip(a, b))


def label(app, text, below=0):
    """Where a text of an axis, a legend or a title is, the first below a line."""
    return app.wait_for(f"{text!r} below {below}", lambda: sorted((n.rect for n in app.nodes() if n.role == "StaticText" and n.text == text and n.rect[1] >= below), key=lambda r: r[1]))[0]


class Look:
    """One picture of the page, asked many times."""
    def __init__(self, app):
        self.app, (self.w, self.h, self.ch, self.rows) = app, app.pixels()

    def at(self, x, y):
        return tuple(self.rows[int(y)][int(x) * self.ch:int(x) * self.ch + 3])

    def expect(self, x, y, color, what):
        got = self.at(x, y)
        self.app.expect(near(got, color), f"{what} at {int(x)},{int(y)}: {got}, not {color}")

    def middle(self, rect, color, what):
        self.expect((rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2, color, what)


def bars(app):
    page(app, "Bars")
    m = marks(app)
    app.expect([x[:2] for x in m] == [("North", "Sold: 5"), ("South", "Sold: 9"), ("West", "Sold: 7")] * 2, f"the marks: {m}")
    for a, b in ((m[0], m[1]), (m[0], m[2])):  # as high as the numbers say, on one line
        app.expect(a[2][3] == b[2][3], "the bars stand on one line")
        high = [r[2][3] - r[2][1] for r in (a, b)]
        want = [float(r[1].split(": ")[1]) for r in (a, b)]
        app.expect(abs(high[0] / high[1] - want[0] / want[1]) < 0.02, f"heights {high} for {want}")
    app.expect(all(r[2][2] - r[2][0] == 40 for r in m[3:]), "20 points wide")
    look = Look(app)
    for r in m:
        look.middle(r[2], BLUE if r in m[:3] else RED, r[0])
    look.expect(m[3][2][0] + 1, m[3][2][1] + 1, (255, 255, 255), "the round corner")
    top = m[0][2][1] - 100, m[0][2][3] + 60
    app.expect(texts(app, top)[:6] == ["North", "South", "West", "0", "5", "10"], f"the axes: {texts(app, top)}")


def lying(app):
    page(app, "Lying")
    m = marks(app)
    app.expect(m[0][2][0] == m[1][2][0] and m[0][2][1] < m[1][2][1] < m[2][2][1], "the bars begin at one line, the first on top")
    one, two, last = m[3:6]
    app.expect(one[2][1] == last[2][1] and one[2][1] < two[2][1], "two bars of one job in a row")
    app.expect(one[2][2] < last[2][0], "and one after the other")
    row = m[6:]
    app.expect(len(row) == 5 and len({r[2][1] for r in row}) == 1, "a chart of one direction has one row")
    ends = sorted((r[2][0], r[2][2]) for r in row)
    app.expect(all(abs(a[1] - b[0]) <= 2 for a, b in zip(ends, ends[1:])), f"stacked without holes: {ends}")


def stacks(app):
    page(app, "Stacks")
    m, look = marks(app), Look(app)
    tea, cake, bread, below = (m[i][2] for i in (0, 2, 4, 5))
    app.expect(abs(tea[1] - cake[3]) <= 1 and abs(cake[1] - bread[3]) <= 1, "one on the other, the first at the bottom")
    app.expect(below[1] == tea[3], "a value below zero hangs from the line")
    for r, c in ((tea, BLUE), (cake, GREEN), (bread, ORANGE), (below, ORANGE)):
        look.middle(r, c, "a part of a stack")
    all_ = m[6:11]
    tops = [min(r[2][1] for r in all_ if r[0] == s) for s in ("North", "South")]
    app.expect(tops[0] == tops[1], "normalized stacks are equally high")
    side = [r[2] for r in m[11:] if r[0] == "North"]
    app.expect(len(side) == 3 and side[0][2] <= side[1][0] and side[1][2] <= side[2][0], f"side by side: {side}")
    app.expect([t for t in texts(app) if t in ("Tea", "Cake", "Bread")] == ["Tea", "Cake", "Bread"] * 3, "a legend each, in the order of the data")


def lines(app):
    page(app, "Lines")
    m, look = marks(app), Look(app)
    for _, _, r in m[:7]:
        look.middle(r, BLUE, "the line of the hill")
    for _, _, r in m[7:14]:
        look.middle(r, GREEN, "the line of the lake")
    a, b = m[0][2], m[1][2]
    look.expect((a[0] + a[2] + b[0] + b[2]) / 4, (a[1] + a[3] + b[1] + b[3]) / 4, BLUE, "half between two values")
    r = m[14 + 7][2]  # the lake's symbols are squares: a corner of one is full
    x, y = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
    look.expect(x + 6 - 1, y - 6 + 1, GREEN, "the corner of a square")
    app.expect(not [t for t in texts(app, (820, 1100)) if t not in ("Hill", "Lake")], f"no axes: {texts(app, (820, 1100))}")


def curves(app):
    page(app, "Curves")
    m, look = marks(app), Look(app)
    ways = ["linear", "monotone", "cardinal", "catmullRom", "start", "center", "end"]
    app.expect(len(m) == 7 * 14, f"{len(m)} marks")
    mid = lambda r: ((r[0] + r[2]) / 2, (r[1] + r[3]) / 2)
    for n, w in enumerate(ways):
        # The second and the third value, at 6 and at 3, and what is half way between them.
        (x1, y1), (x2, y2) = (mid(m[n * 14 + 2 * i][2]) for i in (1, 2))
        near_, far, x = (x1 * 0.8 + x2 * 0.2), (x1 * 0.2 + x2 * 0.8), (x1 + x2) / 2
        def is_line(x, y):
            return any(near(look.at(x, y + d), BLUE, 90) for d in (-1, 0, 1))
        want = {"start": (y2, y2), "end": (y1, y1), "center": (y1, y2)}.get(w)
        if want:
            app.expect(is_line(near_, want[0]) and is_line(far, want[1]), f"{w}: the steps")
        else:
            app.expect(is_line(x, (y1 + y2) / 2), f"{w}: through the middle")
            straight = is_line(near_, y1 * 0.8 + y2 * 0.2)
            app.expect(straight == (w == "linear"), f"{w}: straight is {straight}")


def areas(app):
    page(app, "Areas")
    m, look = marks(app), Look(app)
    for part, name in enumerate(("standard", "normalized", "center")):
        hill, lake = (m[part * 14 + k * 7 + 3][2] for k in (0, 1))  # at the hour 3
        app.expect(abs(hill[1] - lake[3]) <= 1, f"{name}: one on the other {hill} {lake}")
        look.middle((hill[0] - 6, *hill[1:]), BLUE, name + ", hill")
        look.middle((lake[0] - 6, *lake[1:]), GREEN, name + ", lake")
    whole = [m[14 + i][2][3] - m[21 + i][2][1] for i in range(7)]
    app.expect(max(whole) - min(whole) <= 1, f"normalized is equally high: {whole}")
    ups = [m[28 + i][2][3] + m[35 + i][2][1] for i in range(7)]
    app.expect(max(ups) - min(ups) <= 4, f"around the middle: {ups}")


def points(app):
    page(app, "Points")
    m, look = marks(app), Look(app)
    for n, (name, value, r) in enumerate(m[:16]):
        if name in ("circle", "square", "diamond", "pentagon"):
            look.expect((r[0] + r[2]) / 2, (r[1] + r[3]) / 2 + 6, BLUE if n % 2 == 0 else (255, 255, 255), f"{name} {n}")
    areas_ = [r[2][2] - r[2][0] for r in m[22:] if r[1].startswith("Height: ")]
    app.expect(areas_[0] < areas_[1], f"a greater value, a greater point: {areas_}")
    x = [(r[2][0] + r[2][2]) / 2 for r in m if r[0] == "3"]
    app.expect(any(near(look.at(x[0], y), (255, 204, 0), 30) for y in range(860, 1100)), "a view as a symbol")


def rules(app):
    page(app, "Rules")
    m, look = marks(app), Look(app)
    goal = next(r for r in m if "6" in r[0] + r[1] and "Goal" in r[0] + r[1])[2]
    app.expect(goal[2] - goal[0] > 500, f"a rule goes over the whole plot: {goal}")
    y = (goal[1] + goal[3]) / 2
    for x in (goal[0] + 10, (goal[0] + goal[2]) / 2 + 30, goal[2] - 10):
        look.expect(x, y, RED, "the goal")
    ann, bob = m[-2][2], m[-1][2]
    look.middle(ann, BLUE, "Ann")
    look.middle(bob, ORANGE, "Bob")
    app.expect(ann[0] < bob[0] < ann[2] < bob[2] and ann[1] < bob[1], "the spans")


def heat(app):
    page(app, "Heat")
    m, look = marks(app), Look(app)
    blues = [look.at((r[2][0] + r[2][2]) / 2, (r[2][1] + r[2][3]) / 2)[0] for r in m[:9]]
    app.expect(all(a > b for a, b in zip(blues, blues[1:])), f"darker with the number: {blues}")
    app.expect({"0", "8"} <= set(texts(app)), "the ends of the legend's strip")
    box, wide = m[9][2], m[10][2]
    app.expect(wide[2] - wide[0] == 60 and wide[3] - wide[1] == 80, f"the size in points: {wide}")
    look.middle(box, RED, "the box")


def sectors(app):
    page(app, "Sectors")
    m, look = marks(app), Look(app)
    rent, food, fun = (r[2] for r in m[:3])
    cx, cy, r = rent[0], (rent[1] + rent[3]) / 2, rent[2] - rent[0]
    look.expect(cx + r / 2, cy, BLUE, "half of all is at the right")
    look.expect(cx - r / 2, cy + r / 2, GREEN, "clockwise from the top")
    look.expect(cx - r / 2, cy - r / 2, ORANGE, "the last one")
    ring = m[3][2]
    x, y, r = (m[4][2][0] + ring[2]) / 2, (ring[1] + ring[3]) / 2, (ring[2] - m[4][2][0]) / 2
    look.expect(x, y, (255, 255, 255), "the hole")
    look.expect(x, y - r * 0.8, (255, 255, 255), "between two of them")
    look.expect(x + r * 0.6, y - r * 0.55, BLUE, "the ring")
    app.cmd(f"touch down {int(x + r * 0.8)} {int(y - 20)}")
    app.wait_text(re.compile(r"^angle (2\d|1\d)$"))
    app.cmd(f"touch move {int(x - r * 0.6)} {int(y - r * 0.55)}")
    app.wait_text(re.compile(r"^angle 8\d$"))
    app.cmd(f"touch up {int(x - r * 0.6)} {int(y - r * 0.55)}")


def dates(app):
    page(app, "Dates")
    t = texts(app)
    app.expect(t[:6] == ["Jan", "Feb", "Mar", "Apr", "May", "Jun"], f"{t[:6]}")
    app.expect({"January", "February", "June"} <= set(t), f"{t}")
    m = marks(app)
    bars_ = [r[2] for r in m[6:12]]
    for r, name in zip(bars_, ("January", "February", "March", "April", "May", "June")):
        n = label(app, name, r[3])
        app.expect(abs((n[0] + n[2]) - (r[0] + r[2])) <= 4, f"{name} is under its bar: {n} {r}")
    app.expect(len([x for x in t if x.endswith("AM") or x.endswith("PM")]) >= 3, f"the hours: {t}")


def axes(app):
    page(app, "Axes")
    t = texts(app)
    app.expect(["0 pc #0 of 3", "6 pc #1 of 3", "12 pc #2 of 3"] == [x for x in t if "pc" in x], f"{t}")
    zero, six = app.find("0 pc #0 of 3").rect, app.find("6 pc #1 of 3").rect
    look, bar = Look(app), marks(app)[0][2]
    app.expect(zero[2] < bar[0], "the labels are on the left")
    look.expect(bar[0] - 10, (six[1] + six[3]) / 2, RED, "a line of the app's color")
    green = label(app, "North")
    app.expect(any(near(look.at(x, y), GREEN, 20) for x in range(green[0], green[2]) for y in range(green[1], green[3])), "a label of the app's color")
    app.expect({"0%", "50%", "100%"} <= set(t), f"the format: {t}")
    app.expect(label(app, "4")[3] < label(app, "100%")[3], "an axis on top")


def titles(app):
    page(app, "Titles")
    m, look = marks(app), Look(app)
    for r, c in zip(m, (RED, GREEN, (0, 0, 0))):
        look.middle(r[2], c, f"the color said for {r[0]}")
    here, sold = app.find("Shops here").rect, app.find("Pieces sold").rect
    app.expect(here[1] > m[0][2][3] and sold[3] < m[1][2][1], "a title below and one on top")
    legend = [n for n in app.nodes() if n.text == "West" and n.role == "StaticText"][0]
    app.expect(any(n.rect[3] <= sold[1] and n.text == "West" for n in app.nodes()), f"the legend is on top: {legend}")
    turned = app.find("Turned").rect
    app.expect(turned[3] - turned[1] > turned[2] - turned[0], f"a title on the left is turned: {turned}")
    app.wait_text("My own legend")
    look.middle(m[5][2], (175, 82, 222), "two colors for three values: the first again")
    r = m[6][2]
    app.expect(near(look.at(r[0] - 4, r[1] + 5), (255, 170, 187), 20), f"the plot's background: {look.at(r[0] - 4, r[1] + 5)}")


def scales(app):
    page(app, "Scales")
    m = marks(app)
    x = lambda i: (m[i][2][0] + m[i][2][2]) / 2
    app.expect(x(0) < 200 and x(4) > x(0), f"without zero it begins at the first: {x(0)}")
    app.expect(x(5) > x(9), "reversed")
    steps = [x(i + 1) - x(i) for i in range(10, 13)]
    app.expect(max(steps) - min(steps) <= 1, f"a logarithmic scale: {steps}")
    app.expect(near((x(14),), (93 + 100 + 20 / 200 * 400,), 4), f"the space at the ends: {x(14)}")
    names = [n for n in app.nodes() if n.text in ("West", "South", "North", "Other") and n.role == "StaticText"]
    app.expect([n.text for n in sorted(names, key=lambda n: n.rect[0])] == ["West", "South", "North", "Other"], "a domain changed by the app")
    r = [(m[i][2][0] + m[i][2][2]) / 2 for i in range(len(m) - 4, len(m))]
    app.expect(max(r[i + 1] - r[i] for i in range(3)) - min(r[i + 1] - r[i] for i in range(3)) <= 2, f"square roots: {r}")
    app.expect(m[-1][2][1] > m[-4][2][1], "turned over")


def notes(app):
    page(app, "Notes")
    m = marks(app)
    for r, name in zip(m, ("n5", "n9", "n7")):
        n = app.find(name).rect
        app.expect(abs(n[0] + n[2] - r[2][0] - r[2][2]) <= 4 and 0 <= r[2][1] - n[3] <= 8, f"{name} stands on its bar: {n} {r}")
    app.expect(app.find(f"w{(m[0][2][2] - m[0][2][0]) // 2}"), "an annotation knows how wide its mark is")
    n = app.find("the last of the hours").rect
    app.expect(n[2] <= 693 and n[2] > 660, f"moved into the chart: {n}")


def effects(app):
    page(app, "Effects")
    m, look = marks(app), Look(app)
    top = [look.at((r[2][0] + r[2][2]) / 2, r[2][1] + 6) for r in m[:3]]
    app.expect(top[1][0] > top[2][0] > top[0][0], f"one gradient for the whole plot: {top}")
    r = m[4][2]
    app.expect(near(look.at(r[0] + 3, r[1] + 3), (255, 255, 255), 90), "cut to a capsule")
    app.expect(sum(look.at(r[2] + 6, (r[1] + r[3]) / 2)) < 700, "with a shadow")
    a, b = m[-2][2], m[-1][2]
    app.expect(b[0] - a[2] < 10, f"moved by 40: {a} {b}")


def proxy(app):
    page(app, "Proxy")
    app.expect(app.find(re.compile(r"^bg NorthSouthWest (\d+) \1$")), f"domain, range and size: {texts(app)}")
    first = marks(app)[3][2]
    x, y = (first[0] + first[2]) / 2, (first[1] + first[3]) / 2
    look = Look(app)
    app.expect(any(near(look.at(x + d, y), GREEN, 60) for d in range(16, 24)), "the ring is around the value")
    app.tap(x + 8, y)
    app.wait_text("at 3 8 domain [0, 6] [0.0, 10.0] true")


def selection(app):
    page(app, "Selection")
    m = marks(app)
    south, west = m[1][2], m[2][2]
    app.cmd(f"touch down {(south[0] + south[2]) // 2} {south[3] - 20}")
    app.wait_for("South", lambda: any("selected South" in l for l in app.log))
    app.settle()
    look = Look(app)
    look.middle(south, BLUE, "what is selected")
    app.expect(near(look.at((west[0] + west[2]) / 2, west[3] - 20), (178, 215, 255), 12), "the others are pale")
    app.cmd(f"touch move {(west[0] + west[2]) // 2} {west[3] - 20}")
    app.wait_for("West", lambda: any("selected West" in l for l in app.log))
    app.cmd(f"touch up {(west[0] + west[2]) // 2} {west[3] - 20}")
    app.wait_for("nil", lambda: any("selected nil" in l for l in app.log))
    line = [r[2] for r in m[3:]]
    x = lambda i: (line[i][0] + line[i][2]) // 2
    y = line[2][1]
    app.cmd(f"drag {x(1)} {y} {x(4)} {y}")
    app.settle()
    app.wait_text("from 1 to 4")
    app.shot("Selection-range")
    app.tap(x(5), y)
    app.wait_text("no range")


def scrolling(app):
    page(app, "Scrolling")
    ys = [r for r in marks(app) if "row 1" in r[0] + r[1]]
    app.expect(ys and ys[0][0] == "row 10", f"begins where it was told: {[r[0] for r in marks(app)][-6:]}")
    y = 460
    app.cmd(f"swipe 560 {y} 260 {y} 120")
    app.settle()
    n = app.wait_text(re.compile(r"^x is [1-9]\d*$"))
    at = int(n.text.split()[-1])
    app.expect(at % 5 == 0, f"rests at a multiple of 5: {at}")
    app.expect(str(at + 5) in texts(app, (500, 560)), f"the axis came along: {texts(app, (500, 560))}")
    app.shot("Scrolling-moved")
    line = label(app, str(at), 500)[0] - 8  # 4 points after its line, which is where the plot begins
    app.expect(abs(line - 93) <= 3, f"the value is at the edge: {line}")
    app.tap_text("Go to 40")
    app.wait_text("x is 40")
    app.expect("45" in texts(app, (500, 560)), f"scrolled by the app: {texts(app, (500, 560))}")


def changing(app):
    page(app, "Changing")
    a, b = (r[2] for r in marks(app))
    x, full = (a[0] + a[2]) / 2, a[3] - (a[3] - a[1]) * 5
    app.cmd("tap-text Grow")
    seen, end = set(), time.time() + 30
    while time.time() < end:
        look = Look(app)
        y = a[3] - 2
        while near(look.at(x, y), RED):
            y -= 1
        seen.add(y)
        if y <= full + 2:
            break
    app.expect(any(full + 20 < y < a[1] - 20 for y in seen), f"it grows, and does not jump: {sorted(seen)}")
    app.settle()
    app.tap_text("Remove")
    app.expect([r[0] for r in marks(app)] == ["A"], f"one is left: {marks(app)}")
    look = Look(app)
    look.middle(b, (255, 255, 255), "the other is gone")


def turned(app):
    page(app, "Turned")
    m, t = marks(app), texts(app)
    app.expect(m[0][2][0] > m[6][2][0], "the first value is on the right")
    app.expect("7.500" in t and "janv." in t and "févr." in t, f"numbers and dates of the language: {t}")
    app.expect(app.find("7.500").rect[2] < m[6][2][0] + 4, "the axis is on the left")
    bars_ = m[14:17]
    app.expect(len({r[2][2] for r in bars_}) == 1 and label(app, "North")[0] > bars_[0][2][2], "the bars begin on the right")


def spoken(app):
    page(app, "Spoken")
    m = marks(app)
    app.expect([r[:2] for r in m] == [("North", "Sold: 5"), ("The south", "9 pieces")], f"{m}")
    app.expect(any(n.id == "south" for n in app.nodes()), "the identifier")


def plots(app):
    page(app, "Plots")
    m, look = marks(app), Look(app)
    app.expect(len(m) == 40 + 40 + 3 + 14 + 14, f"{len(m)} marks")
    app.expect(m[39][2][2] - m[39][2][0] > 1.8 * (m[0][2][2] - m[0][2][0]), "the size of each")
    app.expect({"even", "odd", "Hill", "Lake"} <= set(texts(app)), "the legends")
    r = m[40 + 20][2]
    look.expect((r[0] + r[2]) / 2, r[1] + 4, RED if 20 % 2 == 0 else GREEN, "the color of each")
    wide = sum(near(look.at(x, r[3] - 4), RED, 60) for x in range(r[0] - 6, r[2] + 6))
    app.expect(7 <= wide <= 9, f"4 points wide: {wide} pixels")


def functions(app):
    page(app, "Functions")
    look = Look(app)
    line = lambda x, y, by=4: any(near(look.at(x + d, y + e), BLUE, 60) for d in range(-by, by + 1) for e in range(-by, by + 1))
    # Three plots, whose corners are at the labels of the y axis: a label is 4 points beside the plot, and 4 points after its line below it.
    high = lambda text, below=0: sum(label(app, text, below)[1::2]) / 2
    wide = lambda text, below: label(app, text, below)[0] - 8
    top, zero = high("1"), high("0")
    x0, x2 = wide("0", zero + 60), wide("2", zero + 60)
    app.expect(line(x0 + (x2 - x0) * 0.7854, top), "the top of the wave is at the half of pi")
    app.expect(line(x0 + (x2 - x0) * 1.5708, zero), "and it is zero at pi")
    low = high("5", zero)
    half = high("0", low)
    x0 = wide("0", half + 60)
    x2 = wide("2", half + 60)
    app.expect(line(x0 + (x2 - x0) / 2, half - (half - low) / 5), "1 / x at 1")
    app.expect(not any(line(x0, y, 1) for y in range(int(low) + 4, int(half) - 4)), "no line at 0, where it is not defined")
    up, middle = high("1.0"), high("0", high("1.0"))
    right = label(app, "1.0")[0] - 8
    r = middle - up
    x = wide("0", middle + r - 4)
    app.expect(abs(x + (right - x) - right) < 1 and line(x + (right - x) * 0.7071, middle - r * 0.7071), "the circle")


def own(app):
    page(app, "Own")
    m = marks(app)
    app.expect(m[0][:2] == ("Good", "Weight: 30"), f"a type of the app: {m[0]}")
    bad = next(r for r in m if r[0] == "Bad")[2]
    x, y = (bad[0] + bad[2]) // 2, bad[3] - 30
    app.cmd(f"touch down {x} {y}")
    app.wait_for("the mood", lambda: any("mood Bad" in l for l in app.log))
    app.cmd(f"touch up {x} {y}")
    app.settle()


def bins(app):
    page(app, "Bins")
    app.wait_text("bins [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100]")
    app.wait_text("months [1, 2, 3, 4, 5] 1")
    app.wait_text("whole [0, 25, 50, 75, 100] 3 1")
    m = sorted(r[2] for r in marks(app))
    app.expect(len(m) == 10 and all(0 <= b[0] - a[2] <= 4 for a, b in zip(m, m[1:])), f"side by side: {m}")


def odd(app):
    """Nothing to show, one value, numbers that are none: no crash, and the chart beside it is drawn."""
    page(app, "Odd")
    m = marks(app)
    app.expect(any(r[0] == "category 29" for r in m), f"the last chart is there: {m[-1:]}")
    t = texts(app)
    app.expect(not any("nan" in x.lower() or "inf" in x.lower() for x in t), f"{t}")


def many(app):
    page(app, "Many")
    start = time.time()
    app.tap_text("Shift")
    app.wait_text("phase 1.000000")
    print(f"3400 marks moved in {time.time() - start:.1f} s")


def dark(app):
    app.cmd("appearance dark")
    for name in ("Stacks", "Lines", "Sectors", "Points", "Heat"):
        app.cmd("open checkcharts://" + name)
        app.settle()
        app.wait_text("page " + name)
        app.shot(name + "-dark")
        if name == "Stacks":
            look, m = Look(app), marks(app)
            look.middle(m[0][2], DARK["blue"], "the first color in the dark")
            look.middle(m[2][2], DARK["green"], "the second")
            look.expect(4, 1600, (0, 0, 0), "the ground")
    app.cmd("appearance light")


def check(app):
    for part in (bars, lying, stacks, lines, curves, areas, points, rules, heat, sectors, dates, axes, titles, scales, notes, effects, proxy, selection, scrolling,
                 changing, turned, spoken, plots, functions, own, bins, odd, many, dark):
        part(app)
    page(app, "Gaps")
    app.expect(app.gaps() == GAPS, f"{app.gaps()}")
