import os
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import server  # noqa: E402
from apptest import App  # noqa: E402

folder = tempfile.TemporaryDirectory(prefix="checknet-")
ca, good, bad = server.certificates(folder.name)
port, tls, untrusted = server.serve(), server.serve(good), server.serve(bad)
ENV = {"CHECKNET_HTTP": f"http://127.0.0.1:{port}", "CHECKNET_TLS": f"https://localhost:{tls}", "CHECKNET_UNTRUSTED": f"https://localhost:{untrusted}"}
ARGS = ["--ios-ca-cert", str(ca)]
GAPS = {"detecting dates, addresses and flights"}
only = os.environ.get("CHECKNET_ONLY", "")


def finished(app, seconds=60):
    last = app.wait_for("the result", lambda: next((s for s in app.log if s.endswith(" failed")), None), seconds)
    for line in app.log:
        if line.startswith(("PASS", "FAIL")):
            print("  " + line, flush=True)
    app.expect(last.endswith(" 0 failed"), last)


def check(app):
    finished(app, 110)
    if only and "proxy" not in only:
        return
    proxy, seen = server.proxy()
    for name, args in ("offline", ["--no-network"]), ("proxy", ["--ios-net-proxy", f"127.0.0.1:{proxy}"]):
        other = App(app.ipa, name, [*ARGS, *args], env={**ENV, "CHECKNET_ONLY": name})
        try:
            finished(other)
        finally:
            other.close()
    app.expect("GET http://allowed.test/through?a=b" in seen, f"the proxy got {seen}")
    app.expect(f"CONNECT localhost:{tls}" in seen, f"the proxy got {seen}")
