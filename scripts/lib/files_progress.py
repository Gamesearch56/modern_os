"""Progress for a copy that moves bytes. A same-disk rename stays silent.

Cancel is a flag (SIGTERM) or a byte in the runtime cancel file. The copy
loop notices between chunks, then the caller rolls the partial tree back.
"""

import json
import os
import signal
import stat
import sys
import time


class Cancelled(Exception):
    pass


_active = False
_op = ""
_name = ""
_dest = ""
_done = 0
_total = 0
_partial = None
_undo = []
_hold = False
_suspend = 0
_rolling = False
_armed = False
_flag = False
_last = 0.0


def cancel_path():
    # Same place the file manager writes when Cancel is pressed.
    base = os.environ.get("XDG_RUNTIME_DIR")
    if not base:
        base = os.environ.get("XDG_STATE_HOME") or os.path.join(
            os.path.expanduser("~"), ".local", "state"
        )
    return os.path.join(base, "modern-files-cancel")


def _armed_signal():
    global _armed
    if _armed:
        return
    _armed = True
    signal.signal(signal.SIGTERM, _mark)
    signal.signal(signal.SIGINT, _mark)


def _mark(_signum, _frame):
    global _flag
    _flag = True


def _file_set():
    try:
        return os.path.getsize(cancel_path()) > 0
    except OSError:
        return False


def check():
    if _rolling:
        return
    if _flag or _file_set():
        raise Cancelled()


def suspend():
    global _suspend
    _suspend += 1


def resume():
    global _suspend
    _suspend = max(0, _suspend - 1)


def hold(on):
    global _hold
    _hold = bool(on)


def _cross(src, dest):
    try:
        return os.lstat(src).st_dev != os.lstat(dest).st_dev
    except OSError:
        return True


def measure(path):
    check()
    try:
        st = os.lstat(path)
    except OSError:
        return 0
    if stat.S_ISLNK(st.st_mode):
        return 0
    if stat.S_ISREG(st.st_mode):
        return int(st.st_size)
    if not stat.S_ISDIR(st.st_mode):
        return 0
    total = 0
    for dirpath, _dirs, files in os.walk(path):
        check()
        for name in files:
            try:
                child = os.lstat(os.path.join(dirpath, name))
            except OSError:
                continue
            if stat.S_ISREG(child.st_mode) and not stat.S_ISLNK(child.st_mode):
                total += int(child.st_size)
    return total


def _emit():
    if not _active or _rolling:
        return
    sys.stderr.write(
        "@ "
        + json.dumps(
            {
                "done": _done,
                "total": _total,
                "name": _name,
                "dest": _dest,
                "op": _op,
            }
        )
        + "\n"
    )
    sys.stderr.flush()


def _clear_cancel():
    try:
        os.remove(cancel_path())
    except OSError:
        pass


def begin(op, sources, dest, force=False):
    # Copy always moves bytes. Move and trash on the same disk are renames.
    global _active, _op, _name, _dest, _done, _total, _partial, _undo, _flag, _last
    if _active or _rolling or _suspend:
        return
    sources = [src for src in sources if src]
    copying = force or op == "copy" or any(_cross(src, dest) for src in sources)
    if not copying or not sources:
        return
    _armed_signal()
    _clear_cancel()
    _flag = False
    _undo = []
    _partial = None
    _op = op
    _dest = dest
    _done = 0
    _name = os.path.basename(sources[0]) or sources[0]
    _total = 0
    _active = True
    for src in sources:
        _total += measure(src)
    _last = 0.0
    _emit()


def note(src, dest, start=False):
    # start is for a real byte copy. A trash rename must not open a card.
    global _name, _dest
    if _rolling or _suspend:
        return
    if not _active:
        if start:
            begin("copy", [src], dest)
        return
    _name = os.path.basename(src) or src
    _dest = dest
    _emit()


def add(n):
    global _done, _last
    check()
    if not _active or _rolling or _suspend or n <= 0:
        return
    _done += n
    now = time.monotonic()
    if _last == 0.0 or now - _last >= 0.25 or _done >= _total:
        _last = now
        _emit()


def partial(path):
    global _partial
    if _rolling or _suspend:
        return
    _partial = path


def commit_copy(path):
    global _partial
    if not _active or _rolling or _suspend:
        return
    if _hold:
        _partial = path
        return
    _partial = None
    _undo.append(("drop", path))


def commit_move(src, dest):
    if not _active or _rolling or _suspend:
        return
    _undo.append(("back", dest, src))


def promote_move(src, dest):
    global _partial
    if not _active or _rolling or _suspend:
        return
    _partial = None
    for i in range(len(_undo) - 1, -1, -1):
        if _undo[i][0] == "drop" and _undo[i][1] == dest:
            _undo[i] = ("back", dest, src)
            return
    _undo.append(("back", dest, src))


def commit_trash(src, stored, root):
    global _partial
    if not _active or _rolling or _suspend:
        return
    _partial = None
    _undo.append(("trash", src, stored, root))


def _quiet(fn):
    try:
        fn()
    except Exception:
        return


def _remove(safe, path):
    if not path or not os.path.lexists(path):
        return
    _quiet(lambda: safe.remove_path(path))


def _put_back(safe, dest, src):
    if not dest or not os.path.lexists(dest):
        return
    if os.path.lexists(src):
        # The original is still in place. Drop the copy we had started.
        _remove(safe, dest)
        return
    parent = os.path.dirname(src)
    if parent and not os.path.isdir(parent):
        return
    _quiet(lambda: safe.move_exact(dest, src))


def _untrash(safe, original, stored, root):
    _put_back(safe, os.path.join(root, "files", stored), original)
    info = os.path.join(root, "info", stored + ".trashinfo")
    _quiet(lambda: os.unlink(info))


def _reset():
    global _active, _partial, _undo, _hold, _flag, _done, _total
    _active = False
    _partial = None
    _undo = []
    _hold = False
    _flag = False
    _done = 0
    _total = 0


def rollback():
    # Unlink a half-written copy, or put a finished move back where it was.
    global _rolling
    _rolling = True
    import files_safe as safe

    partial_path = _partial
    items = list(_undo)
    try:
        _remove(safe, partial_path)
        for item in reversed(items):
            if item[0] == "drop":
                _remove(safe, item[1])
            elif item[0] == "back":
                _put_back(safe, item[1], item[2])
            elif item[0] == "trash":
                _untrash(safe, item[1], item[2], item[3])
    finally:
        _rolling = False
        _reset()
