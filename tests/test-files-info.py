#!/usr/bin/env python3
"""Files Properties and "Open with": facts, folder counts, drives, matching programs."""
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
INFO = os.path.join(ROOT, "scripts", "files-info.sh")
OPEN = os.path.join(ROOT, "scripts", "files-open.sh")
FAILS = []


def check(cond, msg):
    if cond:
        print("test-files-info: ok %s" % msg)
    else:
        print("test-files-info: FAIL %s" % msg, file=sys.stderr)
        FAILS.append(msg)


def run(*args, env=None):
    out = subprocess.run([INFO, *args], capture_output=True, timeout=60, env=env)
    lines = out.stdout.decode("utf-8").strip().splitlines()
    return out.returncode, json.loads(lines[-1]) if lines else {}


def desktop(folder, name, body):
    with open(os.path.join(folder, name + ".desktop"), "w") as f:
        f.write("[Desktop Entry]\nType=Application\nExec=sh %F\n" + body)


def main():
    tmp = tempfile.mkdtemp(prefix="modern-files-info-")
    try:
        share = os.path.join(tmp, "share")
        apps = os.path.join(share, "applications")
        mime = os.path.join(share, "mime")
        os.makedirs(apps)
        os.makedirs(os.path.join(mime, "text"))
        desktop(apps, "editor", "Name=Editor\nName[de]=Texteditor\nMimeType=text/plain;\n")
        desktop(apps, "pyide", "Name=PyIDE\nMimeType=text/x-python;\n")
        desktop(apps, "player", "Name=Player\nMimeType=audio/mpeg;audio/*;\n")
        desktop(apps, "helper", "Name=Helper\nNoDisplay=true\nMimeType=audio/mpeg;\n")
        desktop(apps, "gone", "Name=Gone\nTryExec=/nonexistent/bin\nMimeType=text/plain;\n")
        desktop(apps, "hidden", "Name=Hidden\nHidden=true\nMimeType=text/plain;\n")
        with open(os.path.join(mime, "subclasses"), "w") as f:
            f.write("text/x-python text/plain\n")
        with open(os.path.join(mime, "text", "plain.xml"), "w") as f:
            f.write('<mime-type xmlns="http://www.freedesktop.org/standards/shared-mime-info" type="text/plain">'
                    '<comment>plain text document</comment><comment xml:lang="de">Einfaches Textdokument</comment>'
                    '</mime-type>')
        # xdg-mime would answer from the real system; a failing one makes
        # these checks use the fallback and the test files above.
        stub = os.path.join(tmp, "bin")
        os.makedirs(stub)
        with open(os.path.join(stub, "xdg-mime"), "w") as f:
            f.write("#!/bin/sh\nexit 1\n")
        os.chmod(os.path.join(stub, "xdg-mime"), 0o755)
        env = dict(os.environ, XDG_DATA_HOME=share, XDG_DATA_DIRS="/nonexistent", LANG="de_DE.UTF-8",
                   PATH=stub + ":" + os.environ.get("PATH", ""))
        text = os.path.join(tmp, "notes.txt")
        with open(text, "w") as f:
            f.write("hello\n")
        song = os.path.join(tmp, "song.mp3")
        open(song, "wb").close()
        os.symlink("notes.txt", os.path.join(tmp, "link"))
        box = os.path.join(tmp, "box")
        sub = os.path.join(box, "sub", "deeper")
        os.makedirs(sub)
        with open(os.path.join(sub, "blob"), "wb") as f:
            f.write(b"x" * 3000)
        with open(os.path.join(box, "top"), "wb") as f:
            f.write(b"y" * 6)

        code, out = run("apps", text, env=env)
        names = [a["name"] for a in out.get("apps", [])]
        check(out.get("mime") == "text/plain" and names == ["Texteditor"],
              "a text file lists editors, in the user's language, without missing or hidden ones")
        code, out = run("apps", song, env=env)
        names = [a["name"] for a in out.get("apps", [])]
        check(names[:1] == ["Helper"] and "Player" in names and "Texteditor" not in names,
              "a song lists players; a menu-hidden helper only for its exact type")
        code, out = run("info", text, env=env)
        check(out.get("ok") and out.get("size") == 6 and out.get("mimeName") == "Einfaches Textdokument",
              "facts carry the size and the type's name in the user's language")
        vol = out.get("volume", {})
        check(vol.get("total", 0) > 0 and vol.get("free", -1) >= 0 and vol.get("mount", "").startswith("/"),
              "facts carry the drive and its free space")
        code, out = run("info", os.path.join(tmp, "link"), env=env)
        check(out.get("link") is True and out.get("target") == "notes.txt", "a link names its target")
        code, out = run("count", box, env=env)
        check(out.get("ok") and out.get("dirs") == 2 and out.get("files") == 2 and out.get("size") == 3006,
              "a folder counts its folders, files and bytes")
        check(run("count", text, env=env)[1].get("error") == "directory", "only a folder can be counted")
        check(run("info", "relative.txt", env=env)[1].get("error") == "badName", "a relative path is refused")
        check(run("info", os.path.join(tmp, "gone"), env=env)[1].get("error") == "missing", "a missing file says so")
        code, out = run("drive", "/", env=env)
        check(out.get("ok") and out.get("mount") == "/" and out.get("total", 0) > 0, "the root drive has a size")
        check(run("drive", tmp, env=env)[1].get("error") == "missing", "a folder that is no mount is not a drive")
        code, out = run("explode", "/x")
        check(code == 2 and out.get("error") == "usage", "an unknown command is a usage error")

        printed = subprocess.run([OPEN, "--print", "--with", "player", song], capture_output=True, timeout=30,
                                 env=dict(env, MODERN_OPEN_ASSUME_EXEC="1"))
        lines = printed.stdout.decode().split()
        check(lines[-2:] == ["player", song], "Open with starts the chosen program on the file")
        bad = subprocess.run([OPEN, "--with", "x;rm", song], capture_output=True, timeout=30)
        check(bad.returncode == 2, "an odd program id is refused")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    if FAILS:
        print("test-files-info: %d failed" % len(FAILS), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
