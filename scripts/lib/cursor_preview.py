"""Cursor themes for Settings → Design, with preview pictures.

    python3 cursor_preview.py CACHE_DIR [ICON_DIRS...]

Prints one JSON object per installed theme (a folder with cursors/):
    {"id", "name", "comment", "previews": {arrow, hand, text, busy}}
"name" and "comment" come from the theme's index.theme. Each preview is
a PNG of that cursor (about 48 px), cut from the Xcursor file and cached
under CACHE_DIR/<theme>/; a missing cursor is left out.
"""
import configparser
import json
import os
import struct
import sys
import zlib

# What the user sees, and the Xcursor names themes use for it.
SHAPES = {
    "arrow": ["left_ptr", "default", "arrow"],
    "hand": ["hand2", "pointer", "hand1", "pointing_hand"],
    "text": ["xterm", "text", "ibeam"],
    "busy": ["watch", "wait", "left_ptr_watch", "progress"],
}
WANT = 48
IMAGE = 0xFFFD0002


def _png(width, height, argb):
    """ARGB (premultiplied, little endian) -> RGBA PNG bytes."""
    rows = []
    for y in range(height):
        row = bytearray(b"\0")
        for x in range(width):
            b, g, r, a = argb[(y * width + x) * 4:(y * width + x) * 4 + 4]
            if a:
                r, g, b = (min(255, c * 255 // a) for c in (r, g, b))
            row += bytes((r, g, b, a))
        rows.append(bytes(row))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    head = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head)
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 6)) + chunk(b"IEND", b""))


def _first_image(path):
    """The image closest to WANT px in an Xcursor file (first frame)."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"Xcur":
        return None
    header, _version, count = struct.unpack_from("<III", data, 4)
    best = None
    for i in range(count):
        kind, subtype, pos = struct.unpack_from("<III", data, header + i * 12)
        if kind != IMAGE:
            continue
        if best is None or abs(subtype - WANT) < abs(best[0] - WANT):
            best = (subtype, pos)
    if best is None:
        return None
    pos = best[1]
    _hsize, _kind, _sub, _ver, width, height = struct.unpack_from("<IIIIII", data, pos)
    pixels = data[pos + 36:pos + 36 + width * height * 4]
    if width == 0 or height == 0 or width > 512 or height > 512 or len(pixels) < width * height * 4:
        return None
    return width, height, pixels


def _preview(theme_dir, theme, shape, cache):
    for name in SHAPES[shape]:
        src = os.path.join(theme_dir, "cursors", name)
        if not os.path.exists(src):
            continue
        real = os.path.realpath(src)
        out = os.path.join(cache, theme, shape + ".png")
        try:
            if os.path.exists(out) and os.path.getmtime(out) >= os.path.getmtime(real):
                return out
            img = _first_image(real)
            if not img:
                continue
            os.makedirs(os.path.dirname(out), exist_ok=True)
            tmp = out + ".tmp"
            with open(tmp, "wb") as f:
                f.write(_png(*img))
            os.replace(tmp, out)
            return out
        except (OSError, struct.error):
            continue
    return ""


def _about(theme_dir):
    cfg = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cfg.read(os.path.join(theme_dir, "index.theme"), encoding="utf-8")
        sect = cfg["Icon Theme"]
        return sect.get("Name", "").strip(), sect.get("Comment", "").strip()
    except (KeyError, configparser.Error, UnicodeDecodeError):
        return "", ""


def main():
    cache = sys.argv[1]
    seen = set()
    for base in sys.argv[2:]:
        if not os.path.isdir(base):
            continue
        for theme in sorted(os.listdir(base)):
            theme_dir = os.path.join(base, theme)
            if theme in seen or not os.path.isdir(os.path.join(theme_dir, "cursors")):
                continue
            seen.add(theme)
            name, comment = _about(theme_dir)
            previews = {s: _preview(theme_dir, theme, s, cache) for s in SHAPES}
            print(json.dumps({"id": theme, "name": name, "comment": comment,
                              "previews": {k: v for k, v in previews.items() if v}},
                             ensure_ascii=False))


if __name__ == "__main__":
    main()
