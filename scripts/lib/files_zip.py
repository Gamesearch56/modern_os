"""Zip a selection, or extract an archive beside itself.

Archives open here — zip, tar, gzip, bz2, xz, and 7z — so a double-click
never leaves this window. Members cannot escape.
"""

import bz2
import gzip
import lzma
import os
import shutil
import stat
import subprocess
import sys
import tarfile
import zipfile

sys.path.insert(0, os.path.dirname(__file__))
import files_ops  # noqa: E402
import files_safe as safe  # noqa: E402

# Declared sizes can lie. Stop after this many bytes have been written.
_LIMIT = 2 * 1024 * 1024 * 1024


def _parts(name):
    text = str(name or "").replace("\\", "/").strip()
    if not text or text.startswith("/"):
        raise safe.Refuse("refused")
    parts = []
    for part in text.split("/"):
        if part in ("", "."):
            continue
        if part == "..":
            raise safe.Refuse("refused")
        parts.append(safe.leaf_name(part))
    if not parts:
        raise safe.Refuse("refused")
    return parts


def _inside(parent, path):
    try:
        parent = os.path.realpath(parent)
        path = os.path.realpath(path)
    except OSError:
        return False
    return path == parent or path.startswith(parent + os.sep)


def _add(archive, src, arc):
    if os.path.islink(src) or not os.path.isfile(src) and not os.path.isdir(src):
        return 0
    if os.path.isfile(src):
        archive.write(src, arc)
        return 1
    count = 0
    for dirpath, dirnames, filenames in os.walk(src, followlinks=False):
        dirnames[:] = [name for name in dirnames if not os.path.islink(os.path.join(dirpath, name))]
        rel = os.path.relpath(dirpath, src)
        base = arc if rel == "." else os.path.join(arc, rel)
        for name in filenames:
            full = os.path.join(dirpath, name)
            if os.path.islink(full):
                continue
            archive.write(full, os.path.join(base, name))
            count += 1
    return count


def cmd_pack(args):
    if len(args) < 2:
        files_ops.fail("usage")
    dest = safe.ensure_mutable(safe.clean(args[0]))
    if os.path.lexists(dest):
        files_ops.fail("taken")
    parent = safe.parent_of(dest)
    sources = []
    for raw in args[1:]:
        src = safe.clean(raw)
        if _inside(src, dest):
            files_ops.fail("refused")
        sources.append(src)
    count = 0
    with zipfile.ZipFile(dest, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for src in sources:
            count += _add(archive, src, os.path.basename(src))
    if count == 0:
        os.unlink(dest)
        files_ops.fail("refused")
    files_ops.emit({"path": dest})


def _spill(incoming, target, written):
    fd = os.open(target, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW | os.O_CLOEXEC, 0o644)
    try:
        while True:
            chunk = incoming.read(1024 * 1024)
            if not chunk:
                break
            written += len(chunk)
            if written > _LIMIT:
                raise safe.Refuse("refused")
            os.write(fd, chunk)
    finally:
        os.close(fd)
    return written


def _member_parts(name):
    if str(name or "").replace("\\", "/").strip().strip("/") in ("", "."):
        return []
    return _parts(name)


def _wrapper(entries, dest):
    # The archive already contains one folder with the destination's name.
    # Writing it again would nest that folder inside itself.
    want = os.path.basename(dest)
    if not want:
        return ""
    top = {}
    for name, is_dir in entries:
        parts = _member_parts(name)
        if not parts:
            continue
        head = parts[0]
        top.setdefault(head, True)
        if len(parts) == 1 and not is_dir:
            top[head] = False
        if len(top) > 1:
            return ""
    if len(top) != 1:
        return ""
    head, is_dir = next(iter(top.items()))
    return head if head == want and is_dir else ""


def _drop(parts, wrapper):
    if wrapper and parts and parts[0] == wrapper:
        return parts[1:]
    return parts


def _unpack_zip(src, dest):
    os.mkdir(dest, 0o755)
    written = 0
    try:
        with zipfile.ZipFile(src) as archive:
            infos = archive.infolist()
            wrapper = _wrapper(
                ((info.filename, info.is_dir() or str(info.filename).endswith("/")) for info in infos),
                dest,
            )
            for info in infos:
                mode = info.external_attr >> 16
                if stat.S_ISLNK(mode):
                    raise safe.Refuse("refused")
                parts = _drop(_member_parts(info.filename), wrapper)
                if not parts:
                    continue
                target = os.path.join(dest, *parts)
                if not _inside(dest, os.path.dirname(target) or dest):
                    raise safe.Refuse("refused")
                if info.is_dir() or str(info.filename).endswith("/"):
                    os.makedirs(target, exist_ok=True)
                    continue
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with archive.open(info) as incoming:
                    written = _spill(incoming, target, written)
    except Exception:
        shutil.rmtree(dest, ignore_errors=True)
        raise


def _lexical_inside(parent, path):
    parent = os.path.abspath(parent)
    path = os.path.abspath(path)
    return path == parent or path.startswith(parent + os.sep)


def _tar_unsafe(info):
    return (
        info.islnk() or info.isdev()
        or info.isfifo() or info.ischr() or info.isblk()
        or (not info.issym() and not info.isfile() and not info.isdir())
    )


def _extract_link(dest, target, linkname):
    # A JRE archive links licenses with "../java.base/...". That target
    # stays in the folder. An absolute link, or one that climbs out, does not.
    if not linkname or "\0" in linkname:
        raise safe.Refuse("refused")
    parent = os.path.dirname(target)
    os.makedirs(parent, exist_ok=True)
    st = os.lstat(parent)
    if not stat.S_ISDIR(st.st_mode) or stat.S_ISLNK(st.st_mode):
        raise safe.Refuse("refused")
    landing = os.path.normpath(linkname if os.path.isabs(linkname) else os.path.join(parent, linkname))
    if not _lexical_inside(dest, landing):
        raise safe.Refuse("refused")
    os.symlink(linkname, target)


def _unpack_tar(src, dest):
    os.mkdir(dest, 0o755)
    written = 0
    try:
        with tarfile.open(src, "r:*") as archive:
            members = list(archive)
            wrapper = _wrapper(((info.name, info.isdir()) for info in members), dest)
            for info in members:
                if _tar_unsafe(info):
                    raise safe.Refuse("refused")
                # `tar czf out .` stores the archive root as "./".
                parts = _drop(_member_parts(info.name), wrapper)
                if not parts:
                    continue
                if info.issym():
                    link_at = os.path.join(dest, *parts)
                    if not _inside(dest, os.path.dirname(link_at) or dest):
                        raise safe.Refuse("refused")
                    _extract_link(dest, link_at, info.linkname or "")
                    continue
                target = os.path.join(dest, *parts)
                if not _inside(dest, os.path.dirname(target) or dest):
                    raise safe.Refuse("refused")
                if info.isdir():
                    os.makedirs(target, exist_ok=True)
                    continue
                os.makedirs(os.path.dirname(target), exist_ok=True)
                incoming = archive.extractfile(info)
                if incoming is None:
                    raise safe.Refuse("refused")
                written = _spill(incoming, target, written)
    except Exception:
        shutil.rmtree(dest, ignore_errors=True)
        raise


_SINGLE = (
    (".gz", gzip.open),
    (".bz2", bz2.open),
    (".xz", lzma.open),
)


def _single_open(src):
    low = os.path.basename(src).lower()
    for suffix, opener in _SINGLE:
        if low.endswith(suffix):
            return opener
    return None


def _unpack_single(src, dest):
    opener = _single_open(src)
    if opener is None:
        files_ops.fail("refused")
    try:
        with opener(src, "rb") as incoming:
            _spill(incoming, dest, 0)
    except Exception:
        try:
            os.unlink(dest)
        except OSError:
            pass
        raise


def _7z_bin():
    return shutil.which("7z") or shutil.which("7za")


def _7z_members(src):
    binary = _7z_bin()
    if not binary:
        raise safe.Refuse("refused")
    try:
        proc = subprocess.run(
            [binary, "l", "-slt", "--", src],
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        raise safe.Refuse("refused") from None
    if proc.returncode != 0:
        raise safe.Refuse("refused")
    src_real = os.path.realpath(src)
    blocks = []
    current = {}
    for line in proc.stdout.splitlines():
        if not line:
            if "Path" in current:
                blocks.append(current)
            current = {}
            continue
        if " = " not in line:
            continue
        key, value = line.split(" = ", 1)
        current[key] = value
    if "Path" in current:
        blocks.append(current)
    members = []
    for block in blocks:
        path = str(block.get("Path") or "")
        if not path:
            continue
        if path == src or (os.path.isabs(path) and os.path.realpath(path) == src_real):
            continue
        # Refuse absolute members and path climbs before 7z writes anything.
        parts = _member_parts(path)
        if not parts:
            continue
        attrs = str(block.get("Attributes") or "")
        is_dir = attrs[:1] == "D" or path.endswith("/") or path.endswith("\\")
        members.append((path.replace("\\", "/"), is_dir))
    return members


def _flatten_wrapper(dest, wrapper):
    if not wrapper:
        return
    nested = os.path.join(dest, wrapper)
    if not os.path.isdir(nested) or os.path.islink(nested):
        return
    for name in os.listdir(nested):
        os.rename(os.path.join(nested, name), os.path.join(dest, name))
    shutil.rmtree(nested)


def _assert_tree(dest):
    for dirpath, dirnames, filenames in os.walk(dest, followlinks=False):
        if not _inside(dest, dirpath):
            raise safe.Refuse("refused")
        for name in dirnames + filenames:
            full = os.path.join(dirpath, name)
            if os.path.islink(full):
                link = os.readlink(full)
                parent = os.path.dirname(full)
                landing = os.path.normpath(
                    link if os.path.isabs(link) else os.path.join(parent, link)
                )
                if not _lexical_inside(dest, landing):
                    raise safe.Refuse("refused")
            elif not _inside(dest, full):
                raise safe.Refuse("refused")


def _unpack_7z(src, dest):
    binary = _7z_bin()
    if not binary:
        raise safe.Refuse("refused")
    members = _7z_members(src)
    wrapper = _wrapper(members, dest)
    os.mkdir(dest, 0o755)
    try:
        try:
            proc = subprocess.run(
                [binary, "x", "-y", f"-o{dest}", "-bso0", "-bsp0", "--", src],
                capture_output=True,
                text=True,
                timeout=600,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired):
            raise safe.Refuse("refused") from None
        if proc.returncode != 0:
            raise safe.Refuse("refused")
        _assert_tree(dest)
        _flatten_wrapper(dest, wrapper)
        _assert_tree(dest)
    except Exception:
        shutil.rmtree(dest, ignore_errors=True)
        raise


def cmd_unpack(args):
    if len(args) != 2:
        files_ops.fail("usage")
    src = safe.clean(args[0])
    dest = safe.ensure_mutable(safe.clean(args[1]))
    if os.path.lexists(dest):
        files_ops.fail("taken")
    low = os.path.basename(src).lower()
    if zipfile.is_zipfile(src):
        _unpack_zip(src, dest)
    elif tarfile.is_tarfile(src):
        _unpack_tar(src, dest)
    elif low.endswith(".7z"):
        _unpack_7z(src, dest)
    elif _single_open(src) is not None:
        _unpack_single(src, dest)
    else:
        files_ops.fail("refused")
    files_ops.emit({"path": dest})


def main(argv):
    commands = {"pack": cmd_pack, "unpack": cmd_unpack}
    if len(argv) < 2 or argv[1] not in commands:
        files_ops.fail("usage")
    try:
        commands[argv[1]](argv[2:])
    except safe.Refuse as exc:
        files_ops.fail(exc.reason)
    except (zipfile.BadZipFile, tarfile.TarError, gzip.BadGzipFile, lzma.LZMAError, EOFError):
        files_ops.fail("refused")
    except FileExistsError:
        files_ops.fail("taken")
    except FileNotFoundError:
        files_ops.fail("missing")
    except OSError:
        files_ops.fail("refused")


if __name__ == "__main__":
    main(sys.argv)
