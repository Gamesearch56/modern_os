"""Facts for the file manager's Properties dialog and its "Open with" menu.
One JSON object per call (scripts/files-info.sh).

  info PATH      type, sizes, times, link target, the drive it is on and
                 its free space, picture size or media length
  count PATH     what a folder holds: total size, files, folders (stops
                 after COUNT_SECONDS and says so)
  drive MOUNT    a mounted drive: label, file system, model, connection,
                 size, used, free, read-only
  apps PATH      the programs that open this kind of file, the default first

A refusal is { "ok": false, "error": ... }; nothing here changes a file.
"""

import configparser
import json
import mimetypes
import os
import pwd
import shutil
import stat
import subprocess
import sys
import time

COUNT_SECONDS = 20
GENERIC = {"application/octet-stream", "inode/x-empty", "all/all", "all/allfiles"}


class Fail(Exception):
    pass


def emit(obj):
    sys.stdout.write(json.dumps(obj) + "\n")


def _path(raw):
    path = os.path.abspath(os.path.expanduser(str(raw or "")))
    if not str(raw or "").startswith(("/", "~")):
        raise Fail("badName")
    return path


def mime_of(path):
    tool = shutil.which("xdg-mime")
    if tool:
        try:
            run = subprocess.run([tool, "query", "filetype", path], capture_output=True, timeout=5)
            out = run.stdout.decode("utf-8", "replace").strip()
            if run.returncode == 0 and "/" in out:
                return out.split(";")[0]
        except (OSError, subprocess.SubprocessError):
            pass
    if os.path.isdir(path):
        return "inode/directory"
    guess = mimetypes.guess_type(path)[0]
    return guess or "application/octet-stream"


def _lang():
    raw = (os.environ.get("LANGUAGE") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "").split(":")[0]
    return raw.split(".")[0]


def mime_name(mime):
    """The type's name in the user's language ("PNG-Bild"), from shared-mime-info."""
    import xml.etree.ElementTree as ET

    lang = _lang()
    tag = "{http://www.w3.org/XML/1998/namespace}lang"
    for base in _data_dirs():
        try:
            tree = ET.parse(os.path.join(base, "mime", mime + ".xml"))
        except (OSError, ET.ParseError):
            continue
        plain, best = "", ""
        for c in tree.getroot().iter("{http://www.freedesktop.org/standards/shared-mime-info}comment"):
            got = c.get(tag)
            if got is None:
                plain = c.text or plain
            elif got in (lang, lang.split("_")[0]) and not best:
                best = c.text or ""
        if best or plain:
            return (best or plain).strip()
    return ""


def volume_of(path):
    """The mount a path lives on, from /proc/self/mountinfo, and its space."""
    real = os.path.realpath(path)
    best = ("/", "", "")
    try:
        with open("/proc/self/mountinfo", encoding="utf-8", errors="replace") as f:
            for line in f:
                left, _, right = line.partition(" - ")
                parts, tail = left.split(), right.split()
                if len(parts) < 5 or len(tail) < 2:
                    continue
                mount = parts[4].replace("\\040", " ")
                if (real == mount or real.startswith(mount.rstrip("/") + "/")) and len(mount) >= len(best[0]):
                    best = (mount, tail[0], tail[1])
    except OSError:
        pass
    out = {"mount": best[0], "fstype": best[1], "device": best[2]}
    try:
        vfs = os.statvfs(real)
        out.update(total=vfs.f_blocks * vfs.f_frsize, free=vfs.f_bavail * vfs.f_frsize,
                   used=(vfs.f_blocks - vfs.f_bfree) * vfs.f_frsize, readOnly=bool(vfs.f_flag & os.ST_RDONLY))
    except OSError:
        pass
    return out


def media_of(path, mime):
    """Picture size, or a song's or video's length, when ffprobe can tell."""
    major = mime.split("/")[0]
    tool = shutil.which("ffprobe")
    if major not in ("image", "video", "audio") or not tool or mime == "image/svg+xml":
        return {}
    try:
        run = subprocess.run([tool, "-v", "error", "-show_entries", "stream=codec_type,width,height:format=duration",
                              "-of", "json", "file:" + path], capture_output=True, timeout=8)
        data = json.loads(run.stdout or b"{}")
    except (OSError, subprocess.SubprocessError, ValueError):
        return {}
    out = {}
    for s in data.get("streams") or []:
        if s.get("codec_type") == "video" and s.get("width"):
            out.update(width=int(s["width"]), height=int(s["height"]))
            break
    try:
        dur = float((data.get("format") or {}).get("duration") or 0)
        if dur > 0 and major != "image":
            out["duration"] = round(dur, 1)
    except (TypeError, ValueError):
        pass
    return out


def cmd_info(args):
    path = _path(args[0] if args else "")
    try:
        st = os.lstat(path)
    except FileNotFoundError:
        raise Fail("missing") from None
    link = stat.S_ISLNK(st.st_mode)
    is_dir = stat.S_ISDIR(st.st_mode) or (link and os.path.isdir(path))
    mime = "inode/directory" if is_dir else mime_of(path)
    try:
        owner = pwd.getpwuid(st.st_uid).pw_name
    except KeyError:
        owner = str(st.st_uid)
    birth = getattr(st, "st_birthtime", 0) or 0
    out = {
        "ok": True, "path": path, "name": os.path.basename(path) or path,
        "folder": os.path.dirname(path) or "/", "dir": bool(is_dir), "link": link,
        "mime": mime, "mimeName": mime_name(mime), "size": -1 if is_dir else int(st.st_size),
        "mtime": int(st.st_mtime), "atime": int(st.st_atime), "ctime": int(st.st_ctime),
        "created": int(birth), "owner": owner,
        "hidden": os.path.basename(path).startswith("."),
        "writable": os.access(path, os.W_OK), "executable": not is_dir and os.access(path, os.X_OK),
        "volume": volume_of(path),
    }
    if link:
        try:
            out["target"] = os.readlink(path)
        except OSError:
            out["target"] = ""
    if not is_dir:
        out.update(media_of(path, mime))
    return out


def cmd_count(args):
    root = _path(args[0] if args else "")
    if not os.path.isdir(root):
        raise Fail("directory")
    start = time.monotonic()
    size = files = dirs = 0
    partial = False
    stack = [root]
    seen = set()
    while stack:
        if time.monotonic() - start > COUNT_SECONDS:
            partial = True
            break
        folder = stack.pop()
        try:
            it = os.scandir(folder)
        except OSError:
            partial = True
            continue
        with it:
            for item in it:
                try:
                    st = item.stat(follow_symlinks=False)
                except OSError:
                    continue
                if stat.S_ISDIR(st.st_mode):
                    dirs += 1
                    if (st.st_dev, st.st_ino) not in seen:
                        seen.add((st.st_dev, st.st_ino))
                        stack.append(item.path)
                else:
                    files += 1
                    size += st.st_size
    return {"ok": True, "path": root, "size": size, "files": files, "dirs": dirs, "partial": partial}


def _lsblk():
    tool = shutil.which("lsblk")
    if not tool:
        return []
    cols = "NAME,PATH,LABEL,MODEL,VENDOR,FSTYPE,SIZE,FSSIZE,FSUSED,FSAVAIL,MOUNTPOINTS,TRAN,RM,RO,TYPE"
    try:
        run = subprocess.run([tool, "-J", "-b", "-o", cols], capture_output=True, timeout=10)
        return json.loads(run.stdout or b"{}").get("blockdevices") or []
    except (OSError, subprocess.SubprocessError, ValueError):
        return []


def _find(nodes, mount, disk=None):
    for node in nodes:
        top = disk or node
        if mount in [m for m in (node.get("mountpoints") or []) if m]:
            return node, top
        hit = _find(node.get("children") or [], mount, top)
        if hit[0]:
            return hit
    return None, None


def _text(v):
    return str(v or "").strip()


def cmd_drive(args):
    mount = _path(args[0] if args else "")
    if not os.path.ismount(mount):
        raise Fail("missing")
    part, disk = _find(_lsblk(), mount)
    vol = volume_of(mount)
    out = {"ok": True, "mount": mount, "fstype": vol.get("fstype", ""), "device": vol.get("device", ""),
           "total": vol.get("total", 0), "free": vol.get("free", 0), "used": vol.get("used", 0),
           "readOnly": vol.get("readOnly", False), "label": "", "model": "", "vendor": "", "connection": "",
           "removable": False}
    if part:
        disk = disk or part
        out.update(label=_text(part.get("label")), fstype=_text(part.get("fstype")) or out["fstype"],
                   device=_text(part.get("path")) or out["device"],
                   model=_text(disk.get("model")), vendor=_text(disk.get("vendor")),
                   connection=_text(disk.get("tran")).lower(),
                   removable=disk.get("rm") in (True, "1", 1), size=int(disk.get("size") or 0))
    return out


def _data_dirs():
    home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    rest = (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    return [d for d in [home] + rest if d]


def _parents(mime):
    """mime, its alias target, and every type it is a kind of (shared-mime-info)."""
    alias, sub = {}, {}
    for base in reversed(_data_dirs()):
        for name, table in (("aliases", alias), ("subclasses", sub)):
            try:
                with open(os.path.join(base, "mime", name), encoding="utf-8", errors="replace") as f:
                    for line in f:
                        parts = line.split()
                        if len(parts) == 2:
                            if table is alias:
                                alias[parts[0]] = parts[1]
                            else:
                                sub.setdefault(parts[0], []).append(parts[1])
            except OSError:
                pass
    first = alias.get(mime, mime)
    out, todo = [], [first]
    while todo:
        m = todo.pop(0)
        if m in out:
            continue
        out.append(m)
        todo += sub.get(m, [])
    # Every text type is plain text to an editor, even one the database misses.
    if out[0].startswith("text/") or out[0] in ("application/json", "application/xml", "application/x-shellscript",
                                                 "application/javascript", "application/toml", "application/x-yaml"):
        out.append("text/plain")
    return [m for m in out if m not in GENERIC]


def _entries():
    """Desktop id -> its [Desktop Entry] values; the user's own files win."""
    seen = {}
    lang = _lang()
    for base in _data_dirs():
        apps = os.path.join(base, "applications")
        for folder, _dirs, names in os.walk(apps):
            for name in names:
                if not name.endswith(".desktop"):
                    continue
                full = os.path.join(folder, name)
                did = os.path.relpath(full, apps)[:-8].replace("/", "-")
                if did in seen:
                    continue
                cp = configparser.RawConfigParser(strict=False, interpolation=None)
                cp.optionxform = str
                try:
                    cp.read(full, encoding="utf-8")
                    e = dict(cp["Desktop Entry"])
                except (configparser.Error, KeyError, UnicodeDecodeError, OSError):
                    continue
                e["_name"] = e.get("Name[%s]" % lang) or e.get("Name[%s]" % lang.split("_")[0]) or e.get("Name", did)
                seen[did] = e
    return seen


def _runnable(e):
    if e.get("Type", "Application") != "Application" or e.get("Hidden", "").lower() == "true":
        return False
    probe = e.get("TryExec") or (e.get("Exec") or "").split(" ")[0]
    return bool(probe) and (os.path.isabs(probe) and os.access(probe, os.X_OK) or shutil.which(probe) is not None)


def cmd_apps(args):
    path = _path(args[0] if args else "")
    if not os.path.exists(path):
        raise Fail("missing")
    mime = "inode/directory" if os.path.isdir(path) else mime_of(path)
    wanted = _parents(mime)
    major = mime.split("/")[0] + "/*"
    default = ""
    tool = shutil.which("xdg-mime")
    if tool:
        try:
            default = subprocess.run([tool, "query", "default", mime], capture_output=True,
                                     timeout=5).stdout.decode().strip()[:-8]
        except (OSError, subprocess.SubprocessError):
            default = ""
    rows = []
    for did, e in _entries().items():
        types = [t for t in (e.get("MimeType") or "").split(";") if t]
        exact = wanted[:1] and wanted[0] in types
        if not (exact or any(t in types for t in wanted[1:]) or major in types):
            continue
        # A helper hidden from menus still opens its own exact type.
        if e.get("NoDisplay", "").lower() == "true" and not exact:
            continue
        if not _runnable(e):
            continue
        rows.append({"id": did, "name": e["_name"], "icon": e.get("Icon", ""), "default": did == default,
                     "exact": bool(exact)})
    rows.sort(key=lambda r: (not r["default"], not r["exact"], r["name"].casefold()))
    return {"ok": True, "path": path, "mime": mime, "apps": rows}


COMMANDS = {"info": cmd_info, "count": cmd_count, "drive": cmd_drive, "apps": cmd_apps}


def main(argv):
    if len(argv) < 3 or argv[1] not in COMMANDS:
        emit({"ok": False, "error": "usage"})
        return 2
    try:
        emit(COMMANDS[argv[1]](argv[2:]))
    except Fail as exc:
        emit({"ok": False, "error": str(exc)})
    except OSError:
        emit({"ok": False, "error": "failed"})
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
