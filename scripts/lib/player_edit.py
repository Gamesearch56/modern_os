"""Marks from the Mediaplayer's edit mode, burned into a copy of a video.

The window sends one JSON spec on stdin:

  { "rotate": 0|90|180|270,          the view's quarter turn, clockwise
    "box": {"w", "h"},               the frame in the units the marks use
    "font": "Inter",
    "marks": [ {...a viewer_edit mark..., "from": s, "to": s}, ... ] }

Every mark shows from `from` to `to` (seconds). Drawn marks become
transparent PNGs (viewer_edit.overlay_argv, one per run of marks that
share their seconds); pixelated areas are cut out of the frame, scaled
down and back up by ffmpeg itself. ffmpeg reads the file as "file:PATH"
and writes H.264 + AAC.
"""

import json
import os
import shutil
import subprocess

import viewer_edit

MAX_MARKS = 200
TURN = {90: "transpose=1,", 180: "hflip,vflip,", 270: "transpose=2,"}
# The container an overwritten file keeps; anything else is saved as a copy.
MUXERS = {"mp4": "mp4", "m4v": "mp4", "mov": "mov", "mkv": "matroska"}


class Bad(Exception):
    pass


def probe(tool, path):
    """The frame as it plays (after its rotation tag): (width, height)."""
    run = subprocess.run([tool, "-v", "error", "-select_streams", "v:0", "-show_entries",
                          "stream=width,height:stream_side_data=rotation:stream_tags=rotate",
                          "-of", "json", "file:" + path], capture_output=True, timeout=60)
    if run.returncode != 0:
        raise Bad("probe")
    try:
        stream = json.loads(run.stdout or b"{}").get("streams", [])[0]
        w, h = int(stream["width"]), int(stream["height"])
    except (ValueError, IndexError, KeyError, TypeError):
        raise Bad("probe") from None
    turn = 0
    for side in stream.get("side_data_list") or []:
        if "rotation" in side:
            turn = int(float(side["rotation"]))
    turn = int(float((stream.get("tags") or {}).get("rotate", turn) or 0))
    if abs(turn) % 180 == 90:
        w, h = h, w
    return w, h


def _seconds(mark):
    try:
        a, b = float(mark.get("from")), float(mark.get("to"))
    except (TypeError, ValueError):
        raise Bad("time") from None
    if not (0 <= a < b <= 86400):
        raise Bad("time")
    return round(a, 3), round(b, 3)


def plan(spec, width, height):
    """Overlay runs and pixelated areas, in drawing order, in frame pixels.

    Returns (turned width, turned height, steps), each step either
    ("png", from, to, [marks]) or ("pixelate", from, to, x, y, w, h, block).
    """
    if not isinstance(spec, dict):
        raise Bad("spec")
    turn = int(spec.get("rotate") or 0)
    if turn not in (0, 90, 180, 270):
        raise Bad("rotate")
    if turn in (90, 270):
        width, height = height, width
    box = spec.get("box") or {}
    try:
        bw, bh = float(box.get("w")), float(box.get("h"))
    except (TypeError, ValueError):
        raise Bad("box") from None
    if not (bw > 0 and bh > 0):
        raise Bad("box")
    sx, sy = width / bw, height / bh
    marks = spec.get("marks") or []
    if not isinstance(marks, list) or len(marks) > MAX_MARKS:
        raise Bad("marks")
    steps = []
    for raw in marks:
        if not isinstance(raw, dict):
            raise Bad("mark")
        a, b = _seconds(raw)
        try:
            mark = viewer_edit.scaled({k: v for k, v in raw.items() if k not in ("from", "to")}, sx, sy)
        except viewer_edit.Bad:
            raise Bad("mark") from None
        if mark.get("kind") == "pixelate":
            x = max(0, min(width - 1, int(mark["x"])))
            y = max(0, min(height - 1, int(mark["y"])))
            w = max(1, min(width - x, int(mark["w"])))
            h = max(1, min(height - y, int(mark["h"])))
            steps.append(("pixelate", a, b, x, y, w, h, max(2, int(mark.get("block", 12)))))
        elif steps and steps[-1][0] == "png" and steps[-1][1:3] == (a, b):
            steps[-1][3].append(mark)
        else:
            steps.append(("png", a, b, [mark]))
    return width, height, steps


def ffmpeg_argv(tool, src, pngs, turn, steps, muxer, out):
    """One ffmpeg run: turn, then every step in order, then even sizes for H.264."""
    graph = ["[0:v]%ssetsar=1[v0]" % TURN.get(turn, "")]
    n, png = 0, 0
    for step in steps:
        on = "enable='between(t,%s,%s)'" % (step[1], step[2])
        if step[0] == "png":
            png += 1
            graph.append("[v%d][%d:v]overlay=0:0:%s[v%d]" % (n, png, on, n + 1))
        else:
            _, _, _, x, y, w, h, block = step
            graph.append("[v%d]split[v%da][v%db];[v%db]crop=%d:%d:%d:%d,scale=%d:%d:flags=area,"
                         "scale=%d:%d:flags=neighbor[p%d];[v%da][p%d]overlay=%d:%d:%s[v%d]"
                         % (n, n, n, n, w, h, x, y, max(1, w // block), max(1, h // block), w, h, n, n, n, x, y, on, n + 1))
        n += 1
    graph.append("[v%d]scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p[vout]" % n)
    cmd = [tool, "-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-i", "file:" + src]
    for p in pngs:
        cmd += ["-i", "file:" + p]
    return cmd + ["-filter_complex", ";".join(graph), "-map", "[vout]", "-map", "0:a?",
                  "-c:v", "libx264", "-preset", "veryfast", "-crf", "20",
                  "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-f", muxer, "file:" + out]


def render(src, spec, muxer, out, workdir):
    """Burn spec's marks into src, written to out. Raises Bad or OSError."""
    ffmpeg, ffprobe, magick = shutil.which("ffmpeg"), shutil.which("ffprobe"), shutil.which("magick")
    if not ffmpeg or not ffprobe or not magick:
        raise Bad("unsupported")
    width, height = probe(ffprobe, src)
    w, h, steps = plan(spec, width, height)
    pngs = []
    for step in steps:
        if step[0] != "png":
            continue
        try:
            cmd = viewer_edit.overlay_argv(magick, w, h, step[3], spec.get("font"))
        except viewer_edit.Bad:
            raise Bad("mark") from None
        run = subprocess.run(cmd, capture_output=True, timeout=120)
        if run.returncode != 0 or not run.stdout:
            raise Bad("failed")
        path = os.path.join(workdir, "mark%03d.png" % len(pngs))
        with open(path, "wb") as f:
            f.write(run.stdout)
        pngs.append(path)
    run = subprocess.run(ffmpeg_argv(ffmpeg, src, pngs, int(spec.get("rotate") or 0), steps, muxer, out),
                         capture_output=True, timeout=4 * 3600)
    if run.returncode != 0 or not os.path.exists(out) or os.path.getsize(out) == 0:
        raise Bad("failed")
