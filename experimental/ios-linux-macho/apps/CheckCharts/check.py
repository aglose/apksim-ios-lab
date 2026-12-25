import os
PAGES = "Bars Lying Stacks Lines Curves Areas Points Rules Heat Sectors Dates Axes Titles Scales Notes Effects Proxy Selection Scrolling Changing Turned Spoken Plots Functions Own Bins Gaps".split()
def check(app):
    for p in PAGES:
        app.cmd("open checkcharts://" + p); app.settle(); app.wait_text("page " + p); app.shot(p)
    app.cmd("appearance dark")
    for p in ("Stacks", "Lines", "Heat", "Sectors", "Points"):
        app.cmd("open checkcharts://" + p); app.settle(); app.wait_text("page " + p); app.shot(p + "-dark")
    print(app.gaps())
