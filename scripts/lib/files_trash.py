"""XDG trash. Only this user's trash directory is emptied."""

import errno
import json
import os
import pwd
import stat
import sys
import time
import urllib.parse

sys.path.insert(0, os.path.dirname(__file__))
import files_ops  # noqa: E402
import files_places as places  # noqa: E402
import files_progress as progress  # noqa: E402
import files_safe as safe  # noqa: E402


def fail(reason):
    print(reason, file=sys.stderr)
    raise SystemExit(1)


def emit(obj):
    json.dump(obj, sys.stdout)
    sys.stdout.write("\n")


def _real_dir(path):
    # A trash folder that is a symlink would empty or fill some other tree.
    if os.path.islink(path):
        raise safe.Refuse("refused")
    os.makedirs(path, exist_ok=True)
    if os.path.islink(path) or not os.path.isdir(path):
        raise safe.Refuse("refused")
    return path


def trash_root():
    data = os.environ.get("XDG_DATA_HOME") or os.path.join(safe.home_dir(), ".local", "share")
    root = _real_dir(os.path.join(data, "Trash"))
    _real_dir(os.path.join(root, "files"))
    _real_dir(os.path.join(root, "info"))
    return root


def _mounts():
    points = []
    try:
        lines = open("/proc/self/mountinfo", encoding="utf-8", errors="replace")
    except OSError:
        return points
    with lines:
        for line in lines:
            parts = line.split()
            if len(parts) < 5:
                continue
            points.append(parts[4].replace("\\040", " ").replace("\\011", "\t"))
    return points


def _dir_id(path):
    try:
        st = os.lstat(path)
    except OSError:
        return None
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISDIR(st.st_mode):
        return None
    if st.st_uid != os.getuid():
        return None
    return (st.st_dev, st.st_ino)


def _fixture():
    # A test points the data directory outside the account home. Emptying
    # trash there must not wipe the disks on the machine running the test.
    try:
        home = os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir)
    except KeyError:
        return False
    data = os.environ.get("XDG_DATA_HOME") or os.path.join(
        os.environ.get("HOME") or home, ".local", "share"
    )
    data = os.path.realpath(data)
    return data != home and not data.startswith(home + os.sep)


def trash_roots():
    # Home trash plus each disk's own trash. A rename onto the same
    # disk never shows up in the home trash, so the list has to read both.
    roots = []
    seen = set()

    def add(root):
        ident = _dir_id(root)
        if ident is None or ident in seen:
            return
        if not _dir_id(os.path.join(root, "files")) or not _dir_id(os.path.join(root, "info")):
            return
        seen.add(ident)
        roots.append(root)

    add(trash_root())
    if _fixture():
        return roots
    uid = str(os.getuid())
    for point in _mounts():
        if safe.protected(point):
            continue
        add(os.path.join(point, ".Trash-" + uid))
        sticky = os.path.join(point, ".Trash")
        try:
            st = os.lstat(sticky)
        except OSError:
            continue
        if stat.S_ISLNK(st.st_mode) or not stat.S_ISDIR(st.st_mode) or not st.st_mode & stat.S_ISVTX:
            continue
        add(os.path.join(sticky, uid))
    return roots


def mount_of(path):
    path = safe.clean(path)
    best = "/"
    try:
        lines = open("/proc/self/mountinfo", encoding="utf-8", errors="replace")
    except OSError:
        return best
    with lines:
        for line in lines:
            parts = line.split()
            if len(parts) < 5:
                continue
            point = parts[4].replace("\\040", " ").replace("\\011", "\t")
            if point != "/" and path != point and not path.startswith(point + "/"):
                continue
            if len(point) > len(best):
                best = point
    return best


def trash_for(src):
    # Same filesystem means the move is one rename. Another disk gets its
    # own trash directory so a large folder is not copied home first.
    home = trash_root()
    try:
        if os.lstat(src).st_dev == os.lstat(os.path.join(home, "files")).st_dev:
            return home
    except OSError:
        return home
    mount = mount_of(src)
    if safe.protected(mount):
        return home
    root = os.path.join(mount, ".Trash-" + str(os.getuid()))
    try:
        if not os.path.lexists(root):
            os.mkdir(root, 0o700)
        st = os.lstat(root)
    except OSError:
        return home
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISDIR(st.st_mode):
        return home
    if st.st_uid != os.getuid():
        return home
    # A removable disk mounted 0777 cannot store a private mode. Copying
    # a large file home instead fills this disk and then reports failure
    # after the bytes have already moved. A rename on the volume is the
    # trash.
    if st.st_mode & 0o022:
        try:
            os.chmod(root, 0o700)
        except OSError:
            pass
    try:
        for sub in ("files", "info"):
            _real_dir(os.path.join(root, sub))
    except (OSError, safe.Refuse):
        return home
    return root


def _write_info(info_dir, name, original):
    tmp = "." + name + ".part"
    info = name + ".trashinfo"
    body = (
        "[Trash Info]\nPath="
        + urllib.parse.quote(original)
        + "\nDeletionDate="
        + time.strftime("%Y-%m-%dT%H:%M:%S")
        + "\n"
    )
    fd = os.open(
        tmp,
        os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW | os.O_CLOEXEC,
        0o600,
        dir_fd=info_dir,
    )
    try:
        os.write(fd, body.encode())
    finally:
        os.close(fd)
    safe.rename_noreplace(info_dir, tmp, info_dir, info)


def trash_one(src):
    src = safe.ensure_mutable(safe.clean(src))
    if not os.path.lexists(src):
        raise FileNotFoundError(src)
    root = trash_for(src)
    progress.note(src, os.path.join(root, "files"))
    progress.check()
    src_dir, src_name = safe.open_parent(src)
    dst_dir = safe.open_dir(os.path.join(root, "files"), True)
    info_dir = safe.open_dir(os.path.join(root, "info"), True)
    try:
        base = safe.leaf_name(src_name)
        stem, ext = os.path.splitext(base)
        stored = None
        copied_across = False
        for n in range(0, 1000):
            cand = base if n == 0 else f"{stem} {n + 1}{ext}"
            try:
                safe.rename_noreplace(src_dir, src_name, dst_dir, cand)
                stored = cand
                break
            except FileExistsError:
                continue
            except OSError as exc:
                if exc.errno != errno.EXDEV:
                    raise
                # Hold the copy so it stays a partial until the info exists.
                # Cancel then removes that copy and leaves the original.
                progress.hold(True)
                try:
                    copied = safe.copy_into(src, os.path.join(root, "files"))
                    stored = os.path.basename(copied)
                    copied_across = True
                finally:
                    progress.hold(False)
                break
        if stored is None:
            raise FileExistsError(base)
        _write_info(info_dir, stored, src)
        progress.commit_trash(src, stored, root)
        if copied_across:
            progress.check()
            safe.remove_path(src)
    finally:
        os.close(src_dir)
        os.close(dst_dir)
        os.close(info_dir)
    return stored


def _needs_copy(src):
    root = trash_for(src)
    files = os.path.join(root, "files")
    try:
        return os.lstat(src).st_dev != os.lstat(files).st_dev
    except OSError:
        return False


def cmd_move(args):
    if not args:
        fail("usage")
    cross = [src for src in args if _needs_copy(src)]
    if cross:
        progress.begin("trash", cross, os.path.join(trash_for(cross[0]), "files"), True)
    reason = None
    count = 0
    items = []
    for src in args:
        try:
            stored = trash_one(src)
            try:
                places.shift_drop([src])
            except OSError:
                pass
            items.append({"path": src, "name": stored})
            count += 1
        except safe.Refuse as exc:
            reason = reason or exc.reason
        except FileNotFoundError:
            reason = reason or "missing"
        except FileExistsError:
            reason = reason or "exists"
        except OSError:
            reason = reason or "refused"
    if reason:
        fail(reason)
    emit({"ok": True, "count": count, "items": items})


def read_info(path):
    original = ""
    when = ""
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            if line.startswith("Path="):
                original = urllib.parse.unquote(line[5:].strip())
            elif line.startswith("DeletionDate="):
                when = line.split("=", 1)[1].strip()
    return original, when


def _rows(root):
    rows = []
    info_dir = os.path.join(root, "info")
    try:
        names = sorted(os.listdir(info_dir))
    except OSError:
        return rows
    for name in names:
        if not name.endswith(".trashinfo"):
            continue
        key = name[: -len(".trashinfo")]
        original, when = read_info(os.path.join(info_dir, name))
        stored = os.path.join(root, "files", key)
        try:
            row = files_ops.entry(stored)
        except OSError:
            row = {
                "name": key,
                "path": stored,
                "dir": False,
                "size": -1,
                "mtime": 0,
                "created": 0,
                "kind": "file",
            }
        row["original"] = original
        row["when"] = when
        rows.append(row)
    return rows


def cmd_list(_args):
    rows = []
    for root in trash_roots():
        rows.extend(_rows(root))
    emit(rows)


def _bad_leaf(key):
    return not key or "/" in key or "\0" in key or "\n" in key or key in (".", "..")


def _restore_from(root, key):
    stored = os.path.join(root, "files", key)
    info = os.path.join(root, "info", key + ".trashinfo")
    if not os.path.lexists(stored) or os.path.islink(info) or not os.path.isfile(info):
        fail("missing")
    return stored, info


def restore_one(key):
    key = key or ""
    if key.startswith("/"):
        leaf = os.path.basename(key.rstrip("/"))
        if _bad_leaf(leaf):
            raise safe.Refuse("bad-path")
        parent = os.path.dirname(os.path.abspath(key))
        if os.path.basename(parent) != "files":
            raise safe.Refuse("bad-path")
        root = os.path.dirname(parent)
        known = {ident for ident in (_dir_id(item) for item in trash_roots()) if ident}
        if _dir_id(root) not in known:
            raise safe.Refuse("refused")
        stored, info = _restore_from(root, leaf)
    else:
        if _bad_leaf(key):
            raise safe.Refuse("bad-path")
        found = []
        for root in trash_roots():
            info = os.path.join(root, "info", key + ".trashinfo")
            stored = os.path.join(root, "files", key)
            if os.path.lexists(stored) and os.path.isfile(info) and not os.path.islink(info):
                found.append((root, stored, info))
        if not found:
            fail("missing")
        found.sort(key=lambda item: os.lstat(item[2]).st_mtime, reverse=True)
        stored, info = found[0][1], found[0][2]
    original, _when = read_info(info)
    dest = safe.ensure_mutable(safe.clean(original))
    parent = safe.parent_of(dest)
    if not os.path.isdir(parent):
        fail("missing")
    src_dir, src_name = safe.open_parent(stored)
    dst_dir, dest_name = safe.open_parent(dest)
    try:
        try:
            safe.rename_noreplace(src_dir, src_name, dst_dir, dest_name)
        except OSError as exc:
            if exc.errno != errno.EXDEV:
                raise
            safe.copy_into(stored, parent)
            safe.remove_path(stored)
    finally:
        os.close(src_dir)
        os.close(dst_dir)
    os.unlink(info)
    return dest


def cmd_restore(args):
    key = args[0] if args else ""
    emit({"path": restore_one(key)})


def _empty_root(root):
    """True once it is empty. One item that stays does not keep the rest."""
    files, info = os.path.join(root, "files"), os.path.join(root, "info")
    left = set()
    for name in os.listdir(files):
        try:
            safe.remove_path(os.path.join(files, name))
        except FileNotFoundError:
            pass
        except (OSError, safe.Refuse):
            left.add(name + ".trashinfo")
    for name in os.listdir(info):
        if name not in left:
            safe.remove_path(os.path.join(info, name))
    return not left


def cmd_empty(_args):
    # What stays belongs to another account, most often root: Files then
    # asks for the password (files-trash-admin.py).
    left = [os.path.realpath(root) for root in trash_roots() if not _empty_root(root)]
    emit({"ok": True, "left": left} if left else {"ok": True})


def main(argv):
    commands = {"move": cmd_move, "list": cmd_list, "restore": cmd_restore, "empty": cmd_empty}
    if len(argv) < 2 or argv[1] not in commands:
        fail("usage")
    try:
        commands[argv[1]](argv[2:])
    except progress.Cancelled:
        progress.rollback()
        emit({"ok": False, "cancelled": True})
    except safe.Refuse as exc:
        fail(exc.reason)
    except FileExistsError:
        fail("exists")
    except FileNotFoundError:
        fail("missing")
    except OSError:
        fail("refused")


if __name__ == "__main__":
    main(sys.argv)
