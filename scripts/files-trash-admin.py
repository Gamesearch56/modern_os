#!/usr/bin/python3 -I
"""Empties what the user's own trash still holds and only root may delete.

Files (Services/FilesTrash) runs this through pkexec once the ordinary
"empty" has left something: a file or folder of another account that lay in
one of the user's folders. Arguments are trash folders; each has to belong
to the account that asked. Every step goes through an open folder and never
follows a link, so a swapped path cannot send the removal elsewhere, and
another file system mounted in there is left alone.
Exit 0 empty, 1 something stayed, 2 refused.
"""

import os
import pwd
import stat
import sys

FOLDER = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC


def is_dir(name, fd):
    return stat.S_ISDIR(os.lstat(name, dir_fd=fd).st_mode)


def open_path(path):
    fd = os.open("/", FOLDER)
    for part in path.split("/")[1:]:
        try:
            below = os.open(part, FOLDER, dir_fd=fd)
        finally:
            os.close(fd)
        fd = below
    return fd


def remove(parent, name, disk):
    if not is_dir(name, parent):
        os.unlink(name, dir_fd=parent)
        return
    fd = os.open(name, FOLDER, dir_fd=parent)
    try:
        if os.fstat(fd).st_dev != disk:
            raise OSError(f"{name}: another file system")
        for child in os.listdir(fd):
            remove(fd, child, disk)
    finally:
        os.close(fd)
    os.rmdir(name, dir_fd=parent)


def is_trash(path, uid):
    parts = path.split("/")
    if not path.startswith("/") or "" in parts[1:] or "." in parts or ".." in parts:
        return False
    return parts[-1] in ("Trash", f".Trash-{uid}") or parts[-2:] == [".Trash", str(uid)]


def empty(path, uid):
    root = open_path(path)
    try:
        if os.fstat(root).st_uid != uid:
            raise PermissionError(path)
        files = os.open("files", FOLDER, dir_fd=root)
        info = os.open("info", FOLDER, dir_fd=root)
    finally:
        os.close(root)
    clean = True
    try:
        disk = os.fstat(files).st_dev
        for name in os.listdir(files):
            try:
                remove(files, name, disk)
            except (OSError, RecursionError) as error:
                print(f"files-trash-admin: {error}", file=sys.stderr)
                clean = False
                continue
            try:
                os.unlink(name + ".trashinfo", dir_fd=info)
            except OSError:
                pass
    finally:
        os.close(files)
        os.close(info)
    return clean


def main(paths):
    try:
        uid = int(os.environ["PKEXEC_UID"])
        pwd.getpwuid(uid)
    except (KeyError, ValueError):
        print("files-trash-admin: run through pkexec", file=sys.stderr)
        return 2
    if not paths or not all(is_trash(path, uid) for path in paths):
        print("files-trash-admin: not a trash folder", file=sys.stderr)
        return 2
    try:
        done = [empty(path, uid) for path in paths]
    except OSError as error:
        print(f"files-trash-admin: {error}", file=sys.stderr)
        return 2
    return 0 if all(done) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
