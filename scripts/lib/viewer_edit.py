"""Marks from the Imageviewer's edit mode, drawn into the picture.

The window sends one JSON spec on stdin; this module turns it into a
single ImageMagick run over pipes (bytes in, bytes out, the file name is
never parsed). Every mark is in pixels of the picture as shown: after its
EXIF orientation and the view's quarter turn, before the crop.

  { "rotate": 0|90|180|270,
    "crop": {"x","y","w","h"} | null,
    "font": "Inter",
    "marks": [
      {"kind": "path", "points": [[x, y], ...], "color": "#rrggbb", "alpha": 1, "width": w},
      {"kind": "rect" | "ellipse", "x", "y", "w", "h", "color", "width"},
      {"kind": "arrow", "points": [[x0, y0], [x1, y1]], "head": [[x, y] x3], "color", "width"},
      {"kind": "text", "x", "y", "text", "size", "color"},
      {"kind": "pixelate", "x", "y", "w", "h", "block"}
    ] }

Marks are drawn in order, so a pixelated area hides what was drawn
before it. The crop comes last.
"""

import re

MAX_MARKS = 500
MAX_POINTS = 100000
MAX_TEXT = 500
COLOR = re.compile(r"^#[0-9a-fA-F]{6}$")


class Bad(Exception):
    pass


def _num(v, lo=-1e6, hi=1e6):
    try:
        n = float(v)
    except (TypeError, ValueError):
        raise Bad("number") from None
    if n != n or n < lo or n > hi:
        raise Bad("range")
    return round(n, 1)


def _pt(p):
    if not isinstance(p, (list, tuple)) or len(p) != 2:
        raise Bad("point")
    return "%s,%s" % (_num(p[0]), _num(p[1]))


def _ink(mark):
    c = str(mark.get("color", ""))
    if not COLOR.match(c):
        raise Bad("color")
    a = _num(mark.get("alpha", 1), 0, 1)
    r, g, b = (int(c[i:i + 2], 16) for i in (1, 3, 5))
    return "rgba(%d,%d,%d,%s)" % (r, g, b, a)


def _box(mark):
    x, y = _num(mark.get("x")), _num(mark.get("y"))
    w, h = _num(mark.get("w"), 0), _num(mark.get("h"), 0)
    return x, y, w, h


def _stroke(mark):
    return ["-fill", "none", "-stroke", _ink(mark), "-strokewidth", str(_num(mark.get("width"), 0.5, 2000))]


def _text(raw):
    # -annotate reads "@file" and expands "%" escapes; neither may reach it.
    s = str(raw).replace("\n", " ")[:MAX_TEXT].replace("\\", "\\\\").replace("%", "%%")
    return "\\" + s if s.startswith("@") else s


def _mark(mark):
    kind = mark.get("kind")
    if kind == "path":
        pts = mark.get("points") or []
        if not pts or len(pts) > MAX_POINTS:
            raise Bad("points")
        line = [_pt(p) for p in pts]
        if len(line) == 1:
            line.append(line[0])
        return _stroke(mark) + ["-draw", "stroke-linecap round stroke-linejoin round polyline " + " ".join(line)]
    if kind == "rect":
        x, y, w, h = _box(mark)
        return _stroke(mark) + ["-draw", "stroke-linejoin round rectangle %s,%s %s,%s" % (x, y, x + w, y + h)]
    if kind == "ellipse":
        x, y, w, h = _box(mark)
        return _stroke(mark) + ["-draw", "ellipse %s,%s %s,%s 0,360" % (x + w / 2, y + h / 2, w / 2, h / 2)]
    if kind == "arrow":
        pts, head = mark.get("points") or [], mark.get("head") or []
        if len(pts) != 2 or len(head) != 3:
            raise Bad("arrow")
        return (_stroke(mark) + ["-draw", "stroke-linecap round line %s %s" % (_pt(pts[0]), _pt(pts[1]))]
                + ["-fill", _ink(mark), "-stroke", "none", "-draw", "polygon " + " ".join(_pt(p) for p in head)])
    if kind == "text":
        if not str(mark.get("text", "")).strip():
            return []
        return ["-fill", _ink(mark), "-stroke", "none", "-pointsize", str(_num(mark.get("size"), 1, 2000)),
                "-gravity", "NorthWest",
                "-annotate", "+%d+%d" % (int(_num(mark.get("x"))), int(_num(mark.get("y")))),
                _text(mark.get("text")), "+gravity"]
    if kind == "pixelate":
        x, y, w, h = (int(v) for v in _box(mark))
        if w < 1 or h < 1:
            return []
        block = max(2, int(_num(mark.get("block", 12), 2, 500)))
        return ["(", "+clone", "-crop", "%dx%d%+d%+d" % (w, h, x, y), "+repage",
                "-scale", "%dx%d!" % (max(1, w // block), max(1, h // block)),
                "-scale", "%dx%d!" % (w, h), ")",
                "-geometry", "%+d%+d" % (x, y), "-composite"]
    raise Bad("kind")


def _family(font):
    font = str(font or "").strip()
    return ["-family", font] if font and re.match(r"^[\w .+-]{1,64}$", font) else []


def overlay_argv(tool, width, height, marks, font=""):
    """A transparent width x height PNG with `marks` on it (the Mediaplayer
    burns these into a video). A pixelated area needs the frame under it,
    so the video side does those itself."""
    if not isinstance(marks, list) or len(marks) > MAX_MARKS:
        raise Bad("marks")
    cmd = [tool, "-size", "%dx%d" % (int(width), int(height)), "xc:none"] + _family(font)
    for mark in marks:
        if not isinstance(mark, dict) or mark.get("kind") == "pixelate":
            raise Bad("mark")
        cmd += _mark(mark)
    return cmd + ["png:-"]


def scaled(mark, sx, sy):
    """mark in other units: x by sx, y by sy, sizes by their mean."""
    s = (sx + sy) / 2
    out = dict(mark)
    for k in ("x", "w"):
        if k in mark:
            out[k] = _num(mark[k]) * sx
    for k in ("y", "h"):
        if k in mark:
            out[k] = _num(mark[k]) * sy
    # A small frame must not shrink a mark below what it may be drawn at.
    for k, least in (("width", 0.5), ("size", 1), ("block", 2)):
        if k in mark:
            out[k] = max(least, _num(mark[k]) * s)
    for k in ("points", "head"):
        if k in mark:
            out[k] = [[_num(p[0]) * sx, _num(p[1]) * sy] for p in (mark[k] or []) if isinstance(p, (list, tuple)) and len(p) == 2]
    return out


def argv(tool, fmt, out_fmt, spec):
    """The ImageMagick command for `spec`, reading fmt:- and writing out_fmt:-."""
    if not isinstance(spec, dict):
        raise Bad("spec")
    marks = spec.get("marks") or []
    if not isinstance(marks, list) or len(marks) > MAX_MARKS:
        raise Bad("marks")
    cmd = [tool, fmt + ":-", "-auto-orient"]
    turn = int(spec.get("rotate") or 0)
    if turn not in (0, 90, 180, 270):
        raise Bad("rotate")
    if turn:
        cmd += ["-rotate", str(turn)]
    cmd += _family(spec.get("font"))
    for mark in marks:
        if not isinstance(mark, dict):
            raise Bad("mark")
        cmd += _mark(mark)
    crop = spec.get("crop")
    if crop:
        x, y, w, h = (int(v) for v in _box(crop))
        if w >= 1 and h >= 1:
            cmd += ["-crop", "%dx%d%+d%+d" % (w, h, x, y), "+repage"]
    return cmd + [out_fmt + ":-"]
