"""Sound, film and pictures. The app checks itself; streams come from here, and what goes to the device is looked at here."""
import contextlib
import http.server
import os
import pathlib
import struct
import tempfile
import threading

from apptest import OUT, App

HLS = pathlib.Path(__file__).parents[1] / "CheckVideo" / "Resources" / "hls"
OWN = pathlib.Path(__file__).parent / "Resources"
NAMED = "video" in os.environ.get("APKSIM_IOS_PLUGINS", "")
THERE = NAMED or (OUT / "plugins" / "video" / "apksim-plugin.properties").exists()
ARGS = ("--plugin", "video") if THERE and not NAMED else ()
# Pictures.m reads files that it damaged.
GAPS = {"ImageIO: a TIFF or BMP file with compressed pixels, tiles, planes, floats or colours that are not RGB",
        "image: a side of more than 32767 pixels, or more than 100 million of them"}
if not THERE:
    GAPS.add('decoders for video and sound (the plugin "video" is not there: PLUGINS.md)')

HEAD = "#EXTM3U\n#EXT-X-VERSION:8\n"
SMALL = '#EXT-X-STREAM-INF:BANDWIDTH=90000,CODECS="avc1.64000a,mp4a.40.2",RESOLUTION=160x96'
LARGE = '#EXT-X-STREAM-INF:BANDWIDTH=190000,CODECS="avc1.64000a,mp4a.40.2",RESOLUTION=320x192'
PIECES = "#EXT-X-TARGETDURATION:1\n"


def pieces(*names, end=True):
    return HEAD + PIECES + "".join(f"#EXTINF:1,\n{n}\n" for n in names) + ("#EXT-X-ENDLIST\n" if end else "")


def words(*cues):
    """A segment of subtitles: its clock is that of the film's segments, whose first picture is at 1.48 s."""
    return "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:133200,LOCAL:00:00:00.000\n\n" + "\n\n".join(f"00:00:0{a:.3f} --> 00:00:0{b:.3f}\n{t}" for a, b, t in cues) + "\n"


TEXTS = {
    "/master.m3u8": HEAD
    + '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES\n'
    '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Deutsch",LANGUAGE="de",AUTOSELECT=YES,URI="high.m3u8"\n'
    '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",LANGUAGE="en",AUTOSELECT=YES,URI="words.m3u8"\n'
    '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="Forced",LANGUAGE="de",FORCED=YES,AUTOSELECT=YES,URI="words.m3u8"\n'
    f'{SMALL},AUDIO="a",SUBTITLES="s"\nts.m3u8\n',
    "/high.m3u8": HEAD + "#EXT-X-TARGETDURATION:3\n#EXTINF:3,\nhigh.aac\n#EXT-X-ENDLIST\n",
    "/words.m3u8": pieces("words0.vtt", "words1.vtt", "words2.vtt"),
    "/words0.vtt": words((0.5, 0.9, "In <b>the</b> first")),
    "/words1.vtt": words(),
    "/words2.vtt": words((2.2, 2.8, "In the third\nand a second line")),
    "/sizes.m3u8": f"{HEAD}{LARGE}\nparts.m3u8\n{SMALL}\nts.m3u8\n",
    "/variables.m3u8": HEAD + '#EXT-X-DEFINE:QUERYPARAM="from"\n#EXT-X-DEFINE:NAME="kind",VALUE="ts"\n' + SMALL + "\ninner.m3u8?from={$from}\n",
    "/inner.m3u8": HEAD + PIECES + '#EXT-X-DEFINE:QUERYPARAM="from"\n#EXT-X-DEFINE:IMPORT="kind"\n#EXTINF:1,\n{$from}.ts\n#EXTINF:1,\n{$kind}2.ts\n#EXT-X-ENDLIST\n',
}


class Streams(http.server.BaseHTTPRequestHandler):
    go = threading.Event()  # the rest of the stream that is late

    def log_message(self, *a):
        pass

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/go":
            self.go.set()
        text = pieces("ts0.ts", "ts1.ts", *(("ts2.ts",) if self.go.is_set() else ()), end=self.go.is_set()) if path == "/late.m3u8" else TEXTS.get(path, "ok" if path == "/go" else None)
        name = pathlib.PurePosixPath(path).name
        there = next((d / name for d in (HLS, OWN) if (d / name).is_file()), None)
        body = text.encode() if text is not None else there.read_bytes() if there else None
        self.send_response(200 if body is not None else 404)
        self.send_header("Content-Length", str(len(body or b"")))
        self.end_headers()
        with contextlib.suppress(OSError):
            self.wfile.write(body or b"")


SERVER = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Streams)
SERVER.daemon_threads = True
threading.Thread(target=SERVER.serve_forever, daemon=True).start()
ENV = {"CHECKMEDIA_HTTP": f"http://127.0.0.1:{SERVER.server_port}"} if THERE else {}
EXITS = 0


def heard(app, **env):
    """What the device is given, left and right, until the app ends."""
    with tempfile.TemporaryDirectory() as tmp:
        raw, config = (pathlib.Path(tmp) / n for n in ("samples.raw", "asound.conf"))
        config.write_text('pcm.null { type null }\n'
                          f'pcm.!default {{ type file slave.pcm "null" file "{raw}" format "raw" }}\n')
        one = App(app.ipa, "CheckMediaMore-sound", [*app.args, "--audio", "on"], env={**ENV, **env, "ALSA_CONFIG_PATH": str(config)}, exits=True)
        try:
            one.wait_exit(0, 60)
        finally:
            one.close()
        app.expect(not one.gaps(), str(one.gaps()))
        data = raw.read_bytes()
    both = struct.unpack(f"<{len(data) // 4 * 2}h", data[:len(data) // 4 * 4])
    return both[::2], both[1::2]


def pitch(part):
    return sum(a < 0 <= b for a, b in zip(part, part[1:])) * 48000 / len(part)


def check(app):
    left, right = heard(app, TONE="1")
    app.expect(len(left) > 24000, f"{len(left)} frames of sound")
    app.expect(not any(left), "sound on the left, though all was to be on the right")
    part = right[4800:14400]
    app.expect(435 <= pitch(part) <= 445 and 16000 < max(part) < 16800, f"{pitch(part)} Hz, up to {max(part)}")
    if THERE:
        # The file has what the device got since it was opened last, which is when the language changed.
        for option, least, most, hertz in (("0", 1.4, 1.8, 440), ("1", 1.4, 2, 880)):
            left, _ = heard(app, HEAR=option)
            app.expect(least < len(left) / 48000 < most, f"{len(left) / 48000} s of the film")
            app.expect(abs(pitch(left[9600:57600]) - hertz) < 20, f"{pitch(left[9600:57600])} Hz, not {hertz}")
        screen(app)


def screen(app):
    """AVKit's player inside another view: into full screen by its button and by Play, back by Close and at the film's end."""
    one = App(app.ipa, "CheckMediaMore-screen", app.args, env={"SCREEN": "1"})
    lines = lambda word: sum(word in line for line in one.log)
    try:
        one.wait_text("Full Screen")
        one.settle()
        one.no_text("Of Numbers")
        x1, _, x2, _ = one.find("Play").rect
        one.tap_text("Full Screen")
        one.wait_text("Of Numbers")
        one.settle()
        one.expect(lines("BEGINS 1") == 1 and lines("THERE") == 1 and not lines("ENDS"), one.tail())
        a1, _, a2, _ = one.find("Play").rect
        one.expect(a1 + a2 > x1 + x2 + 20, "the controls did not move to the middle of the screen")
        one.keep("full")
        one.tap_text("Close")
        one.wait_text("Full Screen")
        one.settle()
        one.expect(one.find("Play").rect[0] == x1, "the controls are not back")
        one.expect(lines("RESTORE") == 1 and lines("ENDS 1") == 1, one.tail())
        one.tap_text("Play")
        one.wait_text("Of Numbers")
        one.wait_text("Full Screen", 25)  # at its end it leaves by itself
        one.settle()
        one.expect(lines("BEGINS 1") == 2 and lines("ENDS 1") == 2, one.tail())
        one.quit()
        one.expect(not one.gaps(), str(one.gaps()))
    finally:
        one.close()
