#!/usr/bin/env python3
"""The optional programs step: a failed download must not end the
installation, and the last page names what is missing."""
import importlib.util
import pathlib
import sys
import tempfile
import types

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "iso/airootfs/usr/lib/modern"))
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("job", ROOT / "iso/airootfs/usr/lib/calamares/modules/modernappsjob/main.py")
job = importlib.util.module_from_spec(spec)
spec.loader.exec_module(job)
job.time.sleep = lambda _s: None


def play(selected, names, broken=(), sync_fails=0):
    """broken: packages no mirror has. Returns (result, storage, installed)."""
    calls = {"sync": 0}
    installed = []

    def fake(cmd, **_kw):
        code = 0
        if "-Sy" in cmd:
            calls["sync"] += 1
            code = 1 if calls["sync"] <= sync_fails else 0
        elif "-S" in cmd:
            pkgs = cmd[cmd.index("--") + 1 :]
            code = 1 if set(pkgs) & set(broken) else 0
            if not code:
                installed.extend(pkgs)
        return types.SimpleNamespace(returncode=code)

    job.subprocess = types.SimpleNamespace(run=fake)
    job.fetch_battlenet = lambda *_a: ("Could not download Battle.net", "x") if "battlenet" in broken else None
    job.add_webapps = lambda *_a: None
    store = {"modernappsInstall": selected, "modernappsNames": names, "rootMountPoint": tempfile.gettempdir(), "username": "ada"}
    lib = types.ModuleType("libcalamares")
    lib.globalstorage = types.SimpleNamespace(value=store.get, insert=store.__setitem__)
    lib.utils = types.SimpleNamespace(warning=lambda _m: None)
    sys.modules["libcalamares"] = lib
    return job.run(), store.get("modernappsFailed"), installed


def check(what, got, want):
    if got != want:
        sys.exit(f"test-modernappsjob: FAIL {what}: {got!r}, not {want!r}")
    print(f"test-modernappsjob: ok {what}")


check("everything downloads", play(["steam", "discord"], ["Steam", "Discord"]), (None, None, ["steam", "discord"]))
check("a mirror that is back on the third try", play(["discord"], ["Discord"], sync_fails=2), (None, None, ["discord"]))
check(
    "one missing program costs only itself",
    play(["steam", "discord", "battlenet"], ["Steam", "Discord", "Battle.net"], broken=("discord",)),
    (None, "Discord", ["steam"]),
)
check(
    "no network at all still finishes the installation",
    play(["nvidia-proprietary", "discord"], ["NVIDIA-Treiber", "Discord"], sync_fails=99),
    (None, "NVIDIA-Treiber, Discord", []),
)
check("Steam gets NVIDIA's 32-bit part only with its driver",
      play(["nvidia-proprietary", "steam"], ["N", "Steam"], broken=("nvidia-utils",))[2], ["steam"])
check("Battle.net is named too", play(["battlenet"], ["Battle.net"], broken=("battlenet",)), (None, "Battle.net", []))
