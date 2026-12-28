"""Writes the headers of MPEG-4 and QuickTime files, and the texts of sounds, for tests: no samples that anything could decode.

    film(tracks, seconds, ...) -> bytes      tracks: video(...) and sound(...)
"""
import struct


def box(kind, *parts):
    body = b"".join(parts)
    return struct.pack(">I", len(body) + 8) + (kind if isinstance(kind, bytes) else kind.encode("latin-1")) + body


def full(kind, version, flags, *parts):
    return box(kind, struct.pack(">I", version << 24 | flags), *parts)


def matrix(a=1, b=0, c=0, d=1, x=0, y=0):
    return struct.pack(">9i", *(int(v * 65536) for v in (a, b, 0, c, d, 0, x, y)), 1 << 30)


def visual(codec, width, height, *more):
    return box(codec, bytes(6), b"\0\1", bytes(16), struct.pack(">HHII", width, height, 72 << 16, 72 << 16), bytes(4), b"\0\1", bytes(32), b"\0\x18\xff\xff", *more)


def esds(kind=0x40):
    return full("esds", 0, 0, b"\x03\x19\0\x01\0", b"\x04\x11", bytes([kind, 0x15]), bytes(11), b"\x05\x02\x12\x10", b"\x06\x01\x02")


def audio(codec, rate, channels, *more, bits=16, version=0, is_float=False, big=True, field=None):
    head = bytes(6) + b"\0\1" + struct.pack(">HHI", version, 0, 0)
    if version == 2:
        head += struct.pack(">HHhHII", 3, 16, -2, 0, 65536, 72) + struct.pack(">dIIIIII", rate, channels, 0x7F000000, bits, is_float | big << 1, 0, 0)
    else:
        head += struct.pack(">HHHHI", channels, bits, 0, 0, rate << 16 if field is None else field) + (bytes(16) if version == 1 else b"")
    return box(codec, head, *more)


def track(kind, entry, number, seconds, scale, step, size, shown=(0, 0), turned=None, before=0, wide=False, group=0, language=0x55C4, tag=None, enabled=True, film_scale=600, tables=True):
    count = round(seconds * scale / step) if tables else 0
    whole = int((seconds + before) * film_scale) if tables else 0
    when = struct.pack(">QQIIQ", 0, 0, number, 0, whole) if wide else struct.pack(">IIIII", 0, 0, number, 0, whole)
    head = full("tkhd", wide, int(enabled), when, bytes(8), struct.pack(">HHhH", 0, group, 256 if kind == "soun" else 0, 0), turned or matrix(), struct.pack(">II", shown[0] << 16, shown[1] << 16))
    long = int(seconds * scale) if tables else 0
    media = full("mdhd", wide, 0, struct.pack(">QQIQ", 0, 0, scale, long) if wide else struct.pack(">IIII", 0, 0, scale, long), struct.pack(">HH", language, 0))
    edits = box("edts", full("elst", 0, 0, struct.pack(">IIiIIiI", 2, int(before * film_scale), -1, 65536, int(seconds * film_scale), 0, 65536))) if before else b""
    table = box("stbl", full("stsd", 0, 0, struct.pack(">I", 1), entry), full("stts", 0, 0, struct.pack(">III", 1, count, step) if count else bytes(4)),
                full("stsz", 0, 0, struct.pack(">II", size if count else 0, count)))
    more = full("elng", 0, 0, tag.encode() + b"\0") if tag else b""
    return box("trak", head, edits, box("mdia", media, full("hdlr", 0, 0, bytes(4), kind.encode(), bytes(13)), more, box("minf", table)))


def overlapping(count, edits):
    """A sound whose `count` samples are all heard at one time, and `edits` parts of two ticks around it, which none of them has its middle in."""
    step, at = 20000, 1 << 30
    table = box("stbl", full("stsd", 0, 0, struct.pack(">I", 1), audio("mp4a", 600, 2, esds())), full("stts", 0, 0, struct.pack(">III", 1, count, step)),
                full("ctts", 1, 0, struct.pack(">I", count), b"".join(struct.pack(">Ii", 1, at - i * step) for i in range(count))),
                full("stsc", 0, 0, struct.pack(">IIII", 1, 1, count, 1)), full("stco", 0, 0, struct.pack(">II", 1, 32)), full("stsz", 0, 0, struct.pack(">II", 1, count)))
    head = full("tkhd", 0, 1, struct.pack(">IIIII", 0, 0, 1, 0, 2 * edits), bytes(8), struct.pack(">HHhH", 0, 0, 256, 0), matrix(), bytes(8))
    media = box("mdia", full("mdhd", 0, 0, struct.pack(">IIII", 0, 0, 600, 1 << 30), struct.pack(">HH", 0x55C4, 0)), full("hdlr", 0, 0, bytes(4), b"soun", bytes(13)), box("minf", table))
    return box("trak", head, box("edts", full("elst", 0, 0, struct.pack(">I", edits), struct.pack(">III", 2, at - 1, 65536) * edits)), media)


def video(codec="avc1", width=64, height=48, number=1, seconds=2, scale=600, step=20, more=(), **k):
    return track("vide", visual(codec, width, height, *more), number, seconds, scale, step, 100, (width, height), **k)


def sound(codec="mp4a", rate=44100, channels=2, number=2, seconds=2, more=None, version=0, bits=16, is_float=False, big=True, field=None, **k):
    return track("soun", audio(codec, rate, channels, *([esds()] if more is None else more), version=version, bits=bits, is_float=is_float, big=big, field=field), number, seconds, rate, 1024, 200, **k)


def locked(kind, codec):
    """An entry's protection: what the codec was before."""
    return [box("sinf", box("frma", codec.encode()), full("schm", 0, 0, b"cbcs", struct.pack(">I", 0x10000)))]


def itunes(**items):
    """Texts as iTunes writes them: itunes(**{"\\xa9nam": "Title"})."""
    values = b"".join(box(k, box("data", struct.pack(">II", 1, 0), v.encode())) for k, v in items.items())
    return box("udta", full("meta", 0, 0, full("hdlr", 0, 0, bytes(4), b"mdir", bytes(13)), box("ilst", values)))


def quicktime(items):
    """Texts as an iPhone writes them, {name: text}."""
    names = b"".join(box("mdta", k.encode()) for k in items)
    values = b"".join(box(struct.pack(">I", i + 1), box("data", struct.pack(">II", 1, 0), v.encode())) for i, v in enumerate(items.values()))
    return box("meta", full("hdlr", 0, 0, bytes(4), b"mdta", bytes(13)), full("keys", 0, 0, struct.pack(">I", len(items)), names), box("ilst", values))


def film(tracks, seconds=2, more=(), wide=False, scale=600, first=None, last=b"", samples=64, before=()):
    whole = int(seconds * scale)
    times = struct.pack(">QQIQ", 0, 0, scale, whole) if wide else struct.pack(">IIII", 0, 0, scale, whole)
    head = full("mvhd", wide, 0, times, struct.pack(">IH", 65536, 256), bytes(10), matrix(), bytes(24), struct.pack(">I", 99))
    return (box("ftyp", b"isom\0\0\2\0isom") if first is None else first) + box("moov", head, *before, *tracks, *more) + last + box("mdat", bytes(samples))


def extends(number=1, step=20, size=100, more=()):
    return box("mvex", *more, full("trex", 0, 0, struct.pack(">IIIII", number, 1, step, size, 0)))


def fragment(number, start, count, lengths=None):
    run = full("trun", 0, 0x100 if lengths else 0, struct.pack(">I", count), struct.pack(f">{count}I", *lengths) if lengths else b"")
    return box("moof", full("mfhd", 0, 0, bytes(4)), box("traf", full("tfhd", 0, 0, struct.pack(">I", number)), full("tfdt", 1, 0, struct.pack(">Q", start)), run)) + box("mdat", bytes(8))


def named(size, count):
    """`count` texts that all use the one name, of that many bytes."""
    one = box(struct.pack(">I", 1), box("data", struct.pack(">II", 1, 0), b"v"))
    return box("meta", full("hdlr", 0, 0, bytes(4), b"mdta", bytes(13)), full("keys", 0, 0, struct.pack(">I", 1), box("mdta", b"k" * size)), box("ilst", one * count))


def nameless(names, count):
    """A list of names and texts that use the last one and are empty."""
    return box("meta", full("hdlr", 0, 0, bytes(4), b"mdta", bytes(13)), full("keys", 0, 0, struct.pack(">I", names), box("mdta") * names), box("ilst", box(struct.pack(">I", names)) * count))


def freeform(size, count):
    """The same of iTunes, whose texts each hold their name."""
    one = box("----", full("mean", 0, 0, b"k" * size), full("name", 0, 0, b"n"), *[box("data", struct.pack(">II", 1, 0), b"v")] * count)
    return box("meta", full("hdlr", 0, 0, bytes(4), b"mdir", bytes(13)), box("ilst", one))


def index(scale, lengths):
    return full("sidx", 0, 0, struct.pack(">IIIIHH", 1, scale, 0, 0, 0, len(lengths)), *(struct.pack(">III", 8, n, 0) for n in lengths))


PNG = b"\x89PNG\r\n\x1a\n and more"


def wav(rate, data, a_second=None):
    form = struct.pack("<HHIIHH", 1, 1, rate, rate * 2 & 0xFFFFFFFF if a_second is None else a_second, 2, 16)
    body = b"WAVEfmt " + struct.pack("<I", 16) + form + b"data" + struct.pack("<I", len(data)) + data
    return b"RIFF" + struct.pack("<I", len(body)) + body


def caf(rate, frames):
    """AAC in packets, with a table that says how many frames count."""
    return (b"caff\0\1\0\0desc" + struct.pack(">Qd4sIIIII", 32, rate, b"aac ", 0, 0, 1024, 1, 0)
            + b"pakt" + struct.pack(">QqqII", 24, 1, frames, 0, 0) + b"data" + struct.pack(">q", -1) + bytes(4000))


def footer(tag):
    """An ID3 tag of version 2.4 with its footer behind it, which its size leaves out."""
    return tag[:5] + bytes([tag[5] | 0x10]) + tag[6:] + b"3DI" + tag[3:5] + bytes([tag[5] | 0x10]) + tag[6:10]


def id3(frames, version=3, flags=0):
    def size(n, safe):
        return bytes(n >> s & 127 for s in (21, 14, 7, 0)) if safe else struct.pack(">I", n)
    body = b""
    for name, data in frames:
        if flags & 0x80 and version == 4:
            data = data.replace(b"\xff", b"\xff\0")
        body += name + (struct.pack(">I", len(data))[1:] if version == 2 else size(len(data), version == 4) + b"\0\0") + data
    body += bytes(20)
    return b"ID3" + bytes([version, 0, flags]) + size(len(body), True) + body


def flac(texts, about=bytes(34)):
    def block(kind, data, last=False):
        return bytes([kind | last << 7]) + struct.pack(">I", len(data))[1:] + data
    words = [f"{k}={v}".encode() for k, v in texts.items()]
    comments = struct.pack("<I", 4) + b"test" + struct.pack("<I", len(words)) + b"".join(struct.pack("<I", len(w)) + w for w in words)
    picture = struct.pack(">II", 3, 9) + b"image/png" + bytes(4) + bytes(16) + struct.pack(">I", len(PNG)) + PNG
    return b"fLaC" + block(0, about) + block(4, comments) + block(6, picture, True)
