"""Web views: without the plugin `web` the text of a page and the gap that names it; with it (APKSIM_WEB_PLUGIN=folder) full pages from a site of our own. The
program checks itself and ends. APKSIM_TEST_WEB=1 insists on the plugin."""
import os
import pathlib
import socket
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import server  # noqa: E402
from apptest import App  # noqa: E402

folder = tempfile.TemporaryDirectory(prefix="checkweb-")
ca, contexts = server.certificates(folder.name)
plugin = os.environ.get("APKSIM_WEB_PLUGIN")
with socket.socket() as s:
    s.bind(("127.0.0.1", 0))
    closed = s.getsockname()[1]
ENV = {"CHECKWEB_CLOSED": f"http://127.0.0.1:{closed}", "CHECKWEB_HTTP": f"http://127.0.0.1:{server.serve()}", **{f"CHECKWEB_{name.upper()}": f"https://localhost:{server.serve(c)}" for name, c in contexts.items()}}
ARGS = ["--ios-ca-cert", str(ca)] + (["--plugin", plugin] if plugin else [])
GAPS = set() if plugin else {'web pages (the plugin "web" is not there: PLUGINS.md)'}
EXITS, SECONDS = 0, 300


def done(app, what):
    for line in app.log:
        if line.startswith("FAIL"):
            print("  " + line, flush=True)
    app.expect(any(s.startswith("DONE") and s.endswith(" 0 failed") for s in app.log), f"{what}: {app.tail()}")


def check(app):
    done(app, "with the network")
    if not plugin:
        app.expect(not os.environ.get("APKSIM_TEST_WEB"), "the plugin web is not there")
        app.expect(app.gaps() == GAPS, app.gaps())
        print("CheckWeb: the plugin web is not there; only the text view was checked")
        return
    other = App(app.ipa, "offline", [*ARGS, "--no-network"], env={**ENV, "CHECKWEB_ONLY": "offline"}, exits=True)
    try:
        other.wait_exit(0, 120)
        done(other, "offline")
    finally:
        other.close()
