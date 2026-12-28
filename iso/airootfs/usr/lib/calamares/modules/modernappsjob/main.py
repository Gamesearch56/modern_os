#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Download optional Programs.

Runs on the live system after install.sh, using the target's pacman
database and this machine's network. Nothing in this list is stored
in the ISO.
"""

import os
import subprocess
import sys
import time

sys.path.insert(0, "/usr/lib/modern")
from install_optional import add_webapps, fetch_battlenet, packages_for, wants_battlenet, webapps_for  # noqa: E402


def _as_list(value):
    if value is None:
        return None
    if isinstance(value, str):
        return [part for part in value.split(",") if part]
    return [str(part) for part in value if str(part)]


def _nvidia_modeset(root, user):
    repo = os.path.join(root, "home", user, "modern_os")
    script = os.path.join(repo, "install/system/nvidia/apply.sh")
    if not user or not os.path.isfile(script):
        return
    subprocess.run(
        [
            "bash",
            "-c",
            'PROVISION_ROOT="$1"; . "$2"; nvidia_apply "$3"',
            "_",
            repo,
            script,
            root,
        ],
        check=False,
    )


def _pacman(root, *args, tries=3, wait=10):
    """A mirror that is being updated is back a moment later."""
    for attempt in range(tries):
        if attempt:
            time.sleep(wait)
        if subprocess.run(["pacman", "--sysroot", root, *args]).returncode == 0:
            return True
    return False


def _install(root, selected):
    """Returns the ticked ids whose packages could not be installed."""
    wanted = [key for key in selected if packages_for([key])]
    if not wanted:
        return []
    if not _pacman(root, "-Sy", "--noconfirm"):
        return wanted
    install = ("-S", "--needed", "--noconfirm", "--")
    if _pacman(root, *install, *packages_for(selected)):
        return []
    # One of them is the problem; the others can still be had.
    failed = []
    for key in sorted(wanted, key=lambda k: k != "nvidia-proprietary"):
        names = packages_for([key])
        if key == "steam" and "nvidia-proprietary" in selected and "nvidia-proprietary" not in failed:
            names.append("lib32-nvidia-utils")
        if not _pacman(root, *install, *names, tries=1):
            failed.append(key)
    return failed


def run():
    import libcalamares

    gs = libcalamares.globalstorage
    selected = _as_list(gs.value("modernappsInstall"))
    if not selected:
        return None
    root = gs.value("rootMountPoint") or ""
    if not root:
        return ("Could not see the installed system", "the selected programs were not downloaded")
    user = str(gs.value("username") or "")
    # The desktop is complete at this point, and the steps that let it start
    # come after this one. A program that cannot be downloaded must not stop
    # them; the last page names it.
    failed = _install(root, selected)
    problem = add_webapps(root, user, webapps_for(selected))
    if problem:
        libcalamares.utils.warning(": ".join(problem))
        failed += [key for key in ("proton-suite", "whatsapp") if webapps_for([key]) and key in selected]
    if wants_battlenet(selected):
        problem = fetch_battlenet(root, user)
        if problem:
            libcalamares.utils.warning(": ".join(problem))
            failed.append("battlenet")
    if "nvidia-proprietary" in selected and "nvidia-proprietary" not in failed:
        _nvidia_modeset(root, user)
    if failed:
        names = dict(zip(selected, _as_list(gs.value("modernappsNames")) or []))
        missing = [str(names.get(key, key)) for key in selected if key in failed]
        libcalamares.utils.warning("not installed: " + ", ".join(missing))
        gs.insert("modernappsFailed", ", ".join(missing))
    return None
