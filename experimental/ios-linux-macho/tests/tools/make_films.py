#!/usr/bin/env python3
"""Makes the clips of apps/CheckVideo with ffmpeg (libx264, libx265 and aac in it), out of pictures that are drawn here, so they are ours.

They are in the repository, as the image that builds the app has no ffmpeg. A picture is 160x96: its upper half says its number, eight squares for
the bits from the highest on, white for 1; the lower half is red, green, blue and a grey of 128.
"""
import pathlib
import struct
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parents[2]
OUT = HERE / "apps" / "CheckVideo" / "Resources"
W, H = 160, 96
LOWER = [(255, 0, 0), (0, 255, 0), (0, 0, 255), (128, 128, 128)]


def picture(n):
    upper = b"".join((b"\xff" if n >> (7 - x // 20) & 1 else b"\0") * 3 for x in range(W))
    lower = b"".join(bytes(LOWER[x // 40]) for x in range(W))
    return upper * (H // 2) + lower * (H // 2)


def ffmpeg(*args, data=None):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-fflags", "+bitexact", *map(str, args)], input=data, check=True)


def film(name, count, *options, rate=25, codec="libx264"):
    exact = ["-flags:v", "+bitexact", "-map_metadata", "-1"]
    ffmpeg("-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", rate, "-i", "-", *exact, "-c:v", codec, "-preset", "veryslow", *options, OUT / name,
           data=b"".join(map(picture, range(count))))


def colours(matrix, full=False):
    """What the stream says, and what ffmpeg makes of our RGB."""
    name = {"bt709": "bt709", "bt601": "smpte170m"}[matrix]
    return ["-vf", f"scale=out_color_matrix={matrix}:out_range={'full' if full else 'limited'}:flags=accurate_rnd+full_chroma_int,format=yuv420p",
            "-colorspace", name, "-color_primaries", name, "-color_trc", name, "-color_range", "pc" if full else "tv"]


def boxes(data, at, end):
    while at < end:
        n = int.from_bytes(data[at : at + 4], "big")
        yield bytes(data[at + 4 : at + 8]), at, at + n
        at += n


def inside(data, path, at=0, end=None):
    """The places of the boxes on the way to one, the outermost first; stsd and the entry in it have more before their boxes."""
    end = end or len(data)
    skip = {b"stsd": 8, b"avc1": 78}
    for kind, a, b in boxes(data, at, end):
        if kind == path[0]:
            return [(a, b)] + (inside(data, path[1:], a + 8 + skip.get(kind, 0), b) if path[1:] else [])
    raise KeyError(path)


def clean_aperture(name, to, w, h, dx, dy):
    """The same film with a clap box: the middle of the w x h that count is dx, dy from the middle of the picture. Its header is at the end."""
    data = bytearray((OUT / name).read_bytes())
    box = struct.pack(">I4s8i", 40, b"clap", w, 1, h, 1, dx, 1, dy, 1)
    way = inside(data, [b"moov", b"trak", b"mdia", b"minf", b"stbl", b"stsd", b"avc1"])
    for a, _ in way:
        data[a : a + 4] = (int.from_bytes(data[a : a + 4], "big") + len(box)).to_bytes(4, "big")
    data[way[-1][1] : way[-1][1]] = box
    kind, a, _ = next(b for b in boxes(data, *(lambda t: (t[-1][0] + 8, t[-1][1]))(inside(data, [b"moov", b"trak"]))) if b[0] == b"tkhd")
    data[a + 84 : a + 92] = struct.pack(">II", w << 16, h << 16)
    (OUT / to).write_bytes(data)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.iterdir():
        old.unlink()
    small = ["-crf", "18", "-g", "25", "-bf", "0"]
    ordered = ["-crf", "18", "-g", "25", "-bf", "3", "-x264-params", "b-adapt=0:open-gop=0"]
    film("numbers.mp4", 75, *ordered, *colours("bt601"))
    film("pieces.mp4", 50, *ordered, *colours("bt601"), "-movflags", "+frag_keyframe+empty_moov+default_base_moof")
    film("live.mp4", 10, *small, *colours("bt601"))
    film("hd.mp4", 2, *small, *colours("bt709"))
    film("full.mp4", 2, *small, *colours("bt601", True))
    film("unsaid.mp4", 2, *small, "-vf", colours("bt601")[1])
    ffmpeg("-display_rotation", "270", "-i", OUT / "live.mp4", "-c", "copy", "-fflags", "+bitexact", OUT / "turned.mov")
    clean_aperture("live.mp4", "cut.mp4", 80, 48, -40, 24)  # the red and the green
    film("hevc.mp4", 10, "-crf", "18", "-tag:v", "hvc1", "-x265-params", "log-level=none", *colours("bt601"), codec="libx265")
    # A second of a tone, so that where it begins can be told from what is heard.
    tone = "aevalsrc='0.5*sin(2*PI*440*t)|0.25*sin(2*PI*440*t)':s=44100:d=1"
    for name, how in {"tone.m4a": ["-c:a", "aac", "-b:a", "96k"], "tone.mp3": ["-c:a", "libmp3lame", "-b:a", "96k"], "tone.wav": ["-ac", "1", "-ar", "8000", "-c:a", "pcm_s16le"],
                      "tone.aiff": ["-t", "0.1", "-c:a", "pcm_s16be"], "tone.aac": ["-c:a", "aac", "-b:a", "96k"]}.items():
        ffmpeg("-f", "lavfi", "-i", tone, "-flags:a", "+bitexact", "-map_metadata", "-1", *how, OUT / name)
    # From its second second on nothing can be decoded, though all the headers are right.
    data = bytearray((OUT / "numbers.mp4").read_bytes())
    _, a, b = next(x for x in boxes(data, 0, len(data)) if x[0] == b"mdat")
    for i in range(a + 8 + (b - a) // 3, b):
        data[i] = i * 7 & 255
    (OUT / "damaged.mp4").write_bytes(data)
    print(*(f"{f.stat().st_size:6} {f.name}" for f in sorted(OUT.iterdir())), sep="\n")


if __name__ == "__main__":
    sys.exit(main())
