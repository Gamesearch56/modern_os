#!/usr/bin/env python3
"""Emptying the trash: one item that cannot go does not keep the rest, and
files-trash-admin.py removes only what lies in a trash of the caller."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADMIN = ROOT / "scripts" / "files-trash-admin.py"
sys.path.insert(0, str(ROOT / "scripts" / "lib"))


def admin(*paths, uid=os.getuid()):
    env = {} if uid is None else {"PKEXEC_UID": str(uid)}
    return subprocess.run([sys.executable, "-I", ADMIN, *map(str, paths)], env=env, capture_output=True, check=False).returncode


def fill(trash):
    for name in ("files", "info"):
        (trash / name).mkdir(parents=True, exist_ok=True)
    (trash / "files" / "tree" / "deep").mkdir(parents=True)
    (trash / "files" / "tree" / "deep" / "file").write_text("x")
    (trash / "files" / "tree" / "link").symlink_to(trash.parent / "outside")
    (trash / "files" / "one").write_text("x")
    for name in ("tree", "one"):
        (trash / "info" / f"{name}.trashinfo").write_text("[Trash Info]\nPath=/x\n")


with tempfile.TemporaryDirectory() as folder:
    top = Path(folder).resolve()
    (top / "outside").mkdir()
    (top / "outside" / "keep").write_text("x")
    trash = top / "Trash"
    fill(trash)

    assert admin(trash, uid=None) == 2, "runs without pkexec"
    assert admin() == 2 and admin(top / "outside") == 2, "takes any folder"
    assert admin(f"{top}/outside/../Trash") == 2, "takes .."
    assert admin(trash, uid=65534 if os.getuid() != 65534 else 0) == 2, "takes another account's trash"
    (top / "alias").mkdir()
    (top / "alias" / "Trash").symlink_to(trash)
    assert admin(top / "alias" / "Trash") == 2, "follows a link"
    assert (trash / "files" / "one").exists()

    assert admin(trash) == 0
    assert not list((trash / "files").iterdir()) and not list((trash / "info").iterdir())
    assert (top / "outside" / "keep").exists(), "a link in the trash was followed"

    # The ordinary empty, with one item that does not go.
    fill(trash)
    guard = trash / "files" / "locked"
    guard.mkdir()
    (guard / "file").write_text("x")
    guard.chmod(0o500)
    (trash / "info" / "locked.trashinfo").write_text("[Trash Info]\nPath=/x\n")
    os.environ["XDG_DATA_HOME"] = str(top)
    import files_safe
    import files_trash

    real = files_safe.remove_path

    def stubborn(path):
        if path.endswith("/files/one"):
            raise PermissionError(path)
        real(path)

    said = []
    files_trash.emit = said.append
    files_safe.remove_path = stubborn
    files_trash.cmd_empty([])
    assert said == [{"ok": True, "left": [str(trash)]}], json.dumps(said)
    assert [p.name for p in (trash / "files").iterdir()] == ["one"], "the rest has to go, write-protected or not"
    assert [p.name for p in (trash / "info").iterdir()] == ["one.trashinfo"]
    files_safe.remove_path = real
    files_trash.cmd_empty([])
    assert said[1] == {"ok": True} and not list((trash / "files").iterdir())
print("test-files-trash-admin: ok")
