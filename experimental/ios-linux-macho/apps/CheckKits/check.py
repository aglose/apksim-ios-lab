"""Linkboard: LinkPresentation (pages from a server of the test's), QuickLookThumbnailing, HomeKit without a home, CarPlay without a
car, MetricKit without payloads."""
import http.server
import struct
import threading
import time
import zlib

NO_PDF = "CGPDFDocument: PDF files are not read"  # until they are: then the plan has a thumbnail
GAPS = {
    NO_PDF,
    "MetricKit: nothing gathers metrics or diagnostics here, no payload will come",
    "UIActivityViewController: a sheet with the items, Copy and the app's own activities, nothing else to share to",
    "QuickLookThumbnailing: a thumbnail of anything but pictures, PDF, films and text",
    "HomeKit: there is no iCloud account, so there are no homes and none can be added",
}



def png(width, height, color):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = (b"\0" + bytes(color) * width) * height
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


PIER = """<!doctype html><html><head><!-- <title>Not this</title> --><title>The pier | Harbour</title>
<script>var x = "<meta property='og:title' content='nor this'>";</script>
<meta content="Harbour &amp; Pier &#8211; opening hours" property="og:title">
<meta property="og:image" content="/pier.png"><link rel="icon" href="/tab.png"><link rel="apple-touch-icon" href="touch.png">
</head><body><p>Open.</p></body></html>"""


class Handler(http.server.BaseHTTPRequestHandler):
    seen = []

    def do_GET(self):
        self.seen.append(self.path)
        if self.path == "/moved":
            self.send_response(302)
            self.send_header("Location", "/pier")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if self.path in ("/slow", "/later"):
            time.sleep(4)
        pages = {"/pier": ("text/html; charset=utf-8", PIER.encode()), "/plain": ("text/html", b"<title>\n Plain\n page </title>"),
                 "/pier.png": ("image/png", png(120, 60, (200, 60, 40))), "/touch.png": ("image/png", png(60, 60, (30, 120, 90)))}
        kind, data = pages.get(self.path, ("text/html", b"?"))
        try:
            self.send_response(200 if self.path in pages else 404)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except OSError:
            pass

    def log_message(self, *a):
        pass


def check(app):
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    server.handle_error = lambda *a: None
    threading.Thread(target=server.serve_forever, daemon=True).start()

    def add(path):
        app.tap_text("Address")
        app.type(f"http://127.0.0.1:{server.server_address[1]}/{path}")
        app.tap_text("Add")

    add("pier")
    app.wait_text("Harbour & Pier – opening hours, image, icon")
    app.wait_text("Harbour & Pier – opening hours, 127.0.0.1")
    app.settle()
    app.shot("card")
    app.expect("/tab.png" not in Handler.seen and "/favicon.ico" not in Handler.seen, Handler.seen)
    app.tap_text("Share link")
    app.wait_text("Copy")
    app.settle()
    app.shot("share")
    app.tap_text("Close")
    app.no_text("Copy")
    add("moved")
    app.wait_text("Harbour & Pier – opening hours, image, icon, moved to pier")
    add("plain")
    app.wait_text("Plain page")
    app.expect(Handler.seen[-1] == "/plain", Handler.seen)
    add("missing")
    app.wait_text("Failed")
    add("slow")
    app.wait_text("Too slow")
    add("later")
    app.wait_text("Cancelled")

    app.tap_text("Files")
    app.wait_text("Saved 40x20")
    app.wait_text("thumbnail 160x80")
    app.wait_text("thumbnail 124x160")
    if NO_PDF not in app.gaps():
        app.wait_text("thumbnail 120x160")
    app.wait_text("generation failed, icon")
    app.wait_text("generation failed, nothing")
    app.shot("files")

    app.tap_text("Around")
    app.tap_text("Add home")
    app.tap_text("Find homes")
    app.wait_text("Links can switch your lights.")
    app.tap_text("Allow")
    app.wait_text("0 homes, allowed")
    app.tap_text("Add home")
    app.wait_text("Sign in to iCloud first")
    app.tap_text("Prepare car")
    app.wait_text("2 items in 2 tabs, wind in section 1, no car")
    app.tap_text("Measure")
    app.wait_text("0 payloads, feed measured, none unknown")
    app.shot("around")
    app.expect(app.gaps() | {NO_PDF} == GAPS, app.gaps() ^ GAPS)
