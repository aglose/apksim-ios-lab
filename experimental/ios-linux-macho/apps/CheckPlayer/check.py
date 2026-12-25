"""AVPlayer without a decoder: assertions at launch (main.m) with a small server, then a film on the screen, `media` and `settle`."""
import http.server
import pathlib
import threading
import time

CLIPS = pathlib.Path(__file__).parent / "Resources"
GAPS = {
    "AVFoundation: video pictures (no decoder in this build)",
    "AVFoundation: video of the kind 'vp09'",
    "AVFoundation: protected media (no FairPlay and no other keys)",
    "AVFoundation: a sound without an end (a radio station: its time passes, nothing is loaded)",
    "AVFoundation: a value of an asset that is asked for on the main thread, while its resource loader needs that thread to load it",
    "AVFoundation: HTTP Live Streaming (playlists are not read)",
}
asked = []


def large(file):
    """The clip with 5 MB between its beginning and its headers, which are at the end."""
    data = file.read_bytes()
    at = data.index(b"moov") - 4
    return data[:at] + (5 << 20).to_bytes(4, "big") + b"free" + bytes((5 << 20) - 8) + data[at:]


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def radio(self):
        self.close_connection = True
        self.send_response(200)
        self.send_header("Content-Type", "audio/mpeg")
        self.send_header("Connection", "close")
        self.end_headers()
        try:
            while True:
                self.wfile.write(bytes(2000))
                time.sleep(0.05)
        except OSError:
            pass

    def ranged(self, body):
        """/ranges/NAME: what `large` makes of the clip, in parts. GET /asked: what was asked for."""
        wanted = self.headers.get("Range", "")
        asked.append(f"{self.path} {wanted} {self.headers.get('X-Token')} {self.headers.get('User-Agent')} {self.headers.get('Cookie')}")
        start, end = wanted.removeprefix("bytes=").split("-")
        part = body[int(start):int(end) + 1]
        self.send_response(206)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Content-Range", f"bytes {start}-{int(start) + len(part) - 1}/{len(body)}")
        self.send_header("Content-Length", str(len(part)))
        self.end_headers()
        self.wfile.write(part)

    def do_GET(self):
        name = self.path.split("/")[-1]
        if name == "radio":
            return self.radio()
        if self.path.startswith("/ranges/"):
            return self.ranged(large(CLIPS / name))
        file = CLIPS / name
        body, status = file.read_bytes() if file.exists() else b"nothing", 200 if file.exists() else 404
        if name == "live.m3u8":
            body, status = b"#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\none.ts\n", 200
        if name == "asked":
            body, status = "\n".join(asked).encode(), 200
        if name == "forbidden.mp4":
            status = 403
        if self.path.startswith("/slow/"):
            time.sleep(1)
        self.send_response(status)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except OSError:  # who cancelled does not listen any more
            pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
ENV = {"CHECKPLAYER_HTTP": f"http://127.0.0.1:{server.server_port}"}


def check(app):
    app.wait_for("its own checks", lambda: any(line.startswith("DONE") for line in app.log), 240)
    failed = [line for line in app.log if line.startswith("FAIL")]
    app.expect(not failed, "\n".join(failed))

    app.tap_text("Start")
    app.wait_text("playing")
    begin = time.time()
    app.settle()  # a film that plays does not keep it waiting
    app.expect(time.time() - begin < 8, "settle waits for the film")
    app.wait_text("time 2.0")
    app.wait_text("time 0.0")  # from the beginning again
    app.wait_text("time 1.0")
    app.expect("playing" in app.cmd("media"), "media says that it plays")
    app.cmd("media pause")
    app.wait_text("paused")
    app.expect("paused 1.50/3.0" in app.cmd("media seek 1.5"), "media seek")
    app.wait_text("time 1.5")
    app.settle()
    app.shot("1-film")
    app.expect(app.pixel(200, 240)[:3] == (0, 0, 0), "a film without a decoder is black")
    app.expect(max(max(p[:3]) for p in app.region(300, 400, 900, 600)) > 100, "and says why")
    first = app.screenshot()
    app.expect(app.screenshot() == first, "a paused film stands still")
    app.cmd("media play")
    app.wait_text("playing")
    app.cmd("home")
    app.cmd("resume")
    app.wait_text("paused")  # as it went to the background
    app.expect(app.raw("media 999 play").startswith("error"), "there is no such player")

    app.tap_text("Full screen")
    app.wait_for("the system's player", lambda: "playing" in app.cmd("media"))
    app.settle()
    app.shot("2-full")
    app.tap_text("Close")
    app.wait_for("it stops", lambda: "playing" not in app.cmd("media"))
