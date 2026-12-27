#!/usr/bin/env python3
"""Imageviewer file layer: listing, facts, refusals, rotation, trash, edit marks."""
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(ROOT, "scripts", "lib"))
import viewer_edit as edit  # noqa: E402
import viewer_formats as formats  # noqa: E402

IO = os.path.join(ROOT, "scripts", "viewer-io.sh")
FAILS = []
HAVE_MAGICK = shutil.which("magick") is not None


def check(cond, msg):
    if cond:
        print("test-viewer: ok %s" % msg)
    else:
        print("test-viewer: FAIL %s" % msg, file=sys.stderr)
        FAILS.append(msg)


def io(*args, env=None, stdin=None):
    run = subprocess.run([IO, *args], capture_output=True, timeout=60, env=env,
                         input=stdin.encode("utf-8") if stdin is not None else None)
    lines = run.stdout.decode("utf-8").strip().splitlines()
    return run.returncode, json.loads(lines[-1]) if lines else {}


def picture(path, size="4x2"):
    if HAVE_MAGICK:
        subprocess.run(["magick", "-size", size, "xc:red", path], check=True, timeout=30)
    else:
        with open(path, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n")


def dims(path):
    out = subprocess.run(["magick", "identify", "-format", "%w %h", path],
                         capture_output=True, timeout=30, check=True)
    return out.stdout.decode().strip()


def test_formats():
    check(formats.supported("A.JPG") and formats.supported("x.webp"), "extensions match without case")
    check(not formats.supported("notes.txt") and not formats.supported("noext"), "other files are not pictures")
    check(formats.mime("a.jpeg") == "image/jpeg", "jpeg has its mime type")
    check(formats.magick_format("a.svg") is None, "vector pictures are never rewritten")
    check(len(set(formats.mime_types())) == len(formats.mime_types()), "mime list has no repeats")


def test_list(tmp):
    for name in ("img10.png", "img2.png", "b[0].jpg", ".hidden.png"):
        picture(os.path.join(tmp, name))
    open(os.path.join(tmp, "notes.txt"), "w").close()
    code, out = io("list", os.path.join(tmp, "img2.png"))
    names = [os.path.basename(p) for p in out.get("items", [])]
    check(code == 0 and names == ["b[0].jpg", "img2.png", "img10.png"], "one picture lists its folder in natural order")
    check(out.get("index") == 1, "the opened picture is the current one")
    code, out = io("list", os.path.join(tmp, ".hidden.png"))
    names = [os.path.basename(p) for p in out.get("items", [])]
    check(".hidden.png" in names and names[out["index"]] == ".hidden.png", "a hidden picture opened directly is kept")
    code, out = io("list", os.path.join(tmp, "notes.txt"))
    check(out.get("ok") and os.path.basename(out["items"][out["index"]]) == "notes.txt",
          "an opened file of another type is still offered")
    code, out = io("list", tmp)
    check(out.get("ok") and out.get("index") == 0 and len(out["items"]) == 3, "a folder lists its pictures")
    sub = os.path.join(tmp, "sub")
    os.mkdir(sub)
    picture(os.path.join(sub, "z.png"))
    code, out = io("list", os.path.join(tmp, "img10.png"), sub)
    names = [os.path.basename(p) for p in out.get("items", [])]
    check(names == ["img10.png", "z.png"], "several paths keep their order and expand folders")
    empty = os.path.join(tmp, "empty")
    os.mkdir(empty)
    check(io("list", empty)[1].get("error") == "empty", "an empty folder says so")
    check(io("list", os.path.join(tmp, "gone.png"))[1].get("error") == "missing", "a missing file says so")
    check(io("list", "relative.png")[1].get("error") == "badName", "a relative path is refused")
    check(io("list", "/dev/null")[1].get("error") == "special", "a device is refused")
    code, out = io("list", "file://" + os.path.join(tmp, "img2.png"))
    check(out.get("ok") is True, "a file:// path lists")


def test_info(tmp):
    path = os.path.join(tmp, "img2.png")
    code, out = io("info", path)
    check(code == 0 and out.get("mime") == "image/png" and out.get("size") == os.path.getsize(path), "facts match the file")
    check(out.get("mtime") == str(os.stat(path).st_mtime_ns), "mtime is exact, as a string")
    check(io("info", tmp)[1].get("error") == "directory", "a folder has no picture facts")


def test_sniff(tmp):
    # An AVIF saved under a .webp name (AI image downloads): its content wins.
    wrong = os.path.join(tmp, "generated.webp")
    with open(wrong, "wb") as f:
        f.write(b"\x00\x00\x00\x1cftypavif\x00\x00\x00\x00mif1")
    code, out = io("info", wrong)
    check(code == 0 and out.get("mime") == "image/avif" and out.get("animated") is False
          and out.get("rotatable") is False, "an AVIF named .webp is shown and treated as AVIF")
    real = os.path.join(tmp, "real.webp")
    with open(real, "wb") as f:
        f.write(b"RIFF\x00\x00\x00\x00WEBPVP8 ")
    check(formats.kind(real) == "webp" and formats.animated(real), "a real WebP keeps its type")
    check(formats.supported("a.avif") and formats.supported("b.HEIC") and formats.supported("c.jxl"),
          "AVIF, HEIC and JPEG XL open in the viewer")


def test_rotate(tmp):
    if not HAVE_MAGICK:
        check(True, "magick not installed; rotation checks skipped")
        return
    path = os.path.join(tmp, "b[0].jpg")
    picture(path, "40x20")
    mtime = str(os.stat(path).st_mtime_ns)
    os.chmod(path, 0o640)
    code, out = io("rotate", path, "90", "--expect", mtime)
    check(code == 0 and out.get("ok") and dims(path) == "20 40", "a bracketed name rotates in place")
    check(oct(os.stat(path).st_mode & 0o777) == "0o640", "rotation keeps the file mode")
    check(io("rotate", path, "90", "--expect", mtime)[1].get("error") == "changed",
          "a picture changed since it was shown is not overwritten")
    check(dims(path) == "20 40", "the refused rotation left the file alone")
    check(io("rotate", path, "45")[1].get("error") == "usage", "only quarter turns are allowed")
    svg = os.path.join(tmp, "v.svg")
    with open(svg, "w") as f:
        f.write('<svg xmlns="http://www.w3.org/2000/svg" width="2" height="1"/>')
    check(io("rotate", svg, "90")[1].get("error") == "unsupported", "a vector picture is not rewritten")
    locked = os.path.join(tmp, "locked.png")
    picture(locked)
    os.chmod(locked, 0o444)
    if os.geteuid() != 0:
        check(io("rotate", locked, "180")[1].get("error") == "denied", "a read-only picture is refused")
    check(io("info", locked)[1].get("writable") is False, "a read-only picture says so")


def _refused(spec):
    try:
        edit.argv("magick", "png", "png", spec)
    except edit.Bad:
        return True
    return False


def test_edit_spec():
    red = {"color": "#e53935", "width": 4}
    cmd = edit.argv("magick", "png", "png", {
        "rotate": 90, "crop": {"x": 1, "y": 2, "w": 30, "h": 20}, "font": "Inter",
        "marks": [dict(red, kind="path", points=[[1, 1]]),
                  {"kind": "text", "x": 3, "y": 4, "text": "@etc/passwd 100%", "size": 20, "color": "#fafafa"},
                  {"kind": "pixelate", "x": 0, "y": 0, "w": 24, "h": 12, "block": 6}]})
    check(cmd[:5] == ["magick", "png:-", "-auto-orient", "-rotate", "90"], "the turn comes before the marks")
    check(cmd[-3:] == ["-crop", "30x20+1+2", "+repage"] or cmd[-4:-1] == ["-crop", "30x20+1+2", "+repage"],
          "the crop comes after every mark")
    check(cmd[-1] == "png:-", "the result goes to stdout")
    check("\\@etc/passwd 100%%" in cmd, "text cannot name a file to read or expand % escapes")
    check(any(a.startswith("stroke-linecap round stroke-linejoin round polyline 1.0,1.0 1.0,1.0") for a in cmd),
          "a single click draws a dot")
    check("4x2!" in cmd and "24x12!" in cmd, "a pixelated area is scaled down by its block and back up")
    check(_refused({"marks": [dict(red, kind="rect", x=0, y=0, w=1, h=1, color="red")]}), "a color is #rrggbb only")
    check(_refused({"marks": [dict(red, kind="laser")]}), "an unknown mark is refused")
    check(_refused({"rotate": 45}), "only quarter turns are allowed")
    check(_refused({"marks": [dict(red, kind="path", points=[[0, 0]] * (edit.MAX_POINTS + 1))]}), "a huge path is refused")
    check(_refused({"marks": [dict(red, kind="rect", x="1; rm", y=0, w=1, h=1)]}), "numbers must be numbers")
    cmd = edit.argv("magick", "png", "png", {"font": "Inter; -write /tmp/x", "marks": []})
    check("-family" not in cmd, "an odd font name is dropped, never passed on")


def test_annotate(tmp):
    if not HAVE_MAGICK:
        check(True, "magick not installed; edit save checks skipped")
        return
    path = os.path.join(tmp, "shot.png")
    picture(path, "40x20")
    spec = json.dumps({"rotate": 0, "crop": {"x": 0, "y": 0, "w": 30, "h": 10},
                       "marks": [{"kind": "rect", "x": 2, "y": 2, "w": 10, "h": 5, "color": "#1e88e5", "width": 2}]})
    env = dict(os.environ, PATH="/nonexistent-wl-copy:" + os.environ.get("PATH", ""))
    code, out = io("annotate", path, "--mode", "copy", "--name", "shot (edited).png", stdin=spec, env=env)
    copy = os.path.join(tmp, "shot (edited).png")
    check(code == 0 and out.get("ok") and out.get("path") == copy and dims(copy) == "30 10", "a copy is saved, cropped")
    check(dims(path) == "40 20", "saving a copy leaves the picture alone")
    code, out = io("annotate", path, "--mode", "copy", "--name", "shot (edited).png", stdin=spec)
    check(out.get("path") == os.path.join(tmp, "shot (edited) 2.png"), "a second copy never replaces the first")
    check(io("annotate", path, "--mode", "copy", "--name", "../x.png", stdin=spec)[1].get("path", "").startswith(tmp),
          "a copy stays beside the picture")
    check(io("annotate", path, "--mode", "copy", "--name", "x.jpg", stdin=spec)[1].get("error") == "badName",
          "a copy keeps the picture's type")
    check(io("annotate", path, "--mode", "overwrite", "--expect", "1", stdin=spec)[1].get("error") == "changed",
          "a picture changed since it was shown is not overwritten")
    mtime = str(os.stat(path).st_mtime_ns)
    code, out = io("annotate", path, "--mode", "overwrite", "--expect", mtime, stdin=spec)
    check(out.get("ok") and dims(path) == "30 10", "overwrite replaces the picture")
    check(io("annotate", path, "--mode", "copy", stdin="{not json")[1].get("error") == "usage", "a broken spec is refused")


def test_trash(tmp):
    home = os.path.join(tmp, "home")
    os.makedirs(home)
    path = os.path.join(home, "pic.png")
    picture(path)
    env = dict(os.environ, HOME=home, XDG_DATA_HOME=os.path.join(home, ".local", "share"))
    code, out = io("trash", path, env=env)
    trashed = os.path.join(home, ".local", "share", "Trash", "files", "pic.png")
    check(code == 0 and out.get("ok") and not os.path.exists(path) and os.path.exists(trashed),
          "trash moves the picture into the trash")
    check(os.path.exists(trashed[:-len("files/pic.png")] + "info/pic.png.trashinfo"), "trash writes its restore note")
    check(io("trash", path, env=env)[1].get("ok") is False, "trashing a gone picture fails cleanly")


def test_usage():
    code, out = io()
    check(code == 2 and out.get("error") == "usage", "no command is a usage error")
    code, out = io("explode", "/x")
    check(code == 2 and out.get("error") == "usage", "an unknown command is a usage error")


def main():
    tmp = tempfile.mkdtemp(prefix="modern-viewer-")
    try:
        test_formats()
        test_list(tmp)
        test_info(tmp)
        test_sniff(tmp)
        test_rotate(tmp)
        test_edit_spec()
        test_annotate(tmp)
        test_trash(tmp)
        test_usage()
    finally:
        for dirpath, _dirs, files in os.walk(tmp):
            for name in files:
                try:
                    os.chmod(os.path.join(dirpath, name), 0o644)
                except OSError:
                    pass
        shutil.rmtree(tmp, ignore_errors=True)
    if FAILS:
        print("test-viewer: %d failed" % len(FAILS), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
