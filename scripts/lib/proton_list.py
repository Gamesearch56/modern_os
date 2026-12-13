"""Every Proton build on this computer, for Settings → Gaming.

    python3 proton_list.py            one JSON array, newest first per kind

Each entry: {"path": dir with the proton script, "name": shown name,
"kind": "steam" | "ge" | "modern" | "custom"}. Looks in Steam's
steamapps/common of every library folder, Steam's compatibilitytools.d
(user and system, where GE-Proton and umu's builds go) and ModernOS's
private GE-Proton (~/.local/share/modern/proton).
"""
import json
import os
import re

HOME = os.path.expanduser("~")


def steam_roots():
    roots = []
    for r in (os.environ.get("STEAM_ROOT", ""), HOME + "/.local/share/Steam", HOME + "/.steam/steam",
              HOME + "/.steam/root", HOME + "/.var/app/com.valvesoftware.Steam/data/Steam"):
        if r and os.path.isdir(r):
            real = os.path.realpath(r)
            if real not in roots:
                roots.append(real)
    return roots


def library_folders(root):
    """steamapps dirs from libraryfolders.vdf ("path" lines)."""
    out = [os.path.join(root, "steamapps")]
    vdf = os.path.join(root, "steamapps", "libraryfolders.vdf")
    try:
        with open(vdf, encoding="utf-8", errors="replace") as f:
            for m in re.finditer(r'"path"\s+"([^"]+)"', f.read()):
                out.append(os.path.join(m.group(1).replace("\\\\", "\\"), "steamapps"))
    except OSError:
        pass
    return out


def display_name(path, fallback):
    """compatibilitytool.vdf's display_name, else the version file, else the folder."""
    try:
        with open(os.path.join(path, "compatibilitytool.vdf"), encoding="utf-8", errors="replace") as f:
            m = re.search(r'"display_name"\s+"([^"]+)"', f.read())
            if m:
                return m.group(1).strip()
    except OSError:
        pass
    try:
        with open(os.path.join(path, "version"), encoding="utf-8", errors="replace") as f:
            parts = f.read().split()
            if len(parts) >= 2 and not parts[1].isdigit():
                return parts[1].strip()
    except OSError:
        pass
    return fallback


def collect():
    seen, found = set(), []

    def add(path, kind):
        if not os.access(os.path.join(path, "proton"), os.X_OK):
            return
        real = os.path.realpath(path)
        if real in seen:
            return
        seen.add(real)
        base = os.path.basename(path.rstrip("/"))
        name = display_name(path, base)
        if kind == "custom" and re.search(r"ge-?proton|proton-ge", name + " " + base, re.I):
            kind = "ge"
        found.append({"path": path, "name": name, "kind": kind})

    def scan(parent, kind, pattern=None):
        try:
            names = sorted(os.listdir(parent))
        except OSError:
            return
        for n in names:
            if pattern and not re.match(pattern, n):
                continue
            add(os.path.join(parent, n), kind)

    private = HOME + "/.local/share/modern/proton"
    scan(private, "modern")
    for root in steam_roots():
        scan(os.path.join(root, "compatibilitytools.d"), "custom")
        for lib in library_folders(root):
            scan(os.path.join(lib, "common"), "steam", r"^Proton")
    for sysdir in ("/usr/share/steam/compatibilitytools.d", "/usr/local/share/steam/compatibilitytools.d"):
        scan(sysdir, "custom")

    order = {"steam": 0, "ge": 1, "modern": 2, "custom": 3}

    def ver_key(e):
        nums = [int(x) for x in re.findall(r"\d+", e["name"])]
        # Experimental first among Steam's, then the highest numbers.
        exp = 0 if "experimental" in e["name"].lower() else 1
        return (order[e["kind"]], exp, [-n for n in nums], e["name"].lower())

    found.sort(key=ver_key)
    return found


if __name__ == "__main__":
    print(json.dumps(collect(), ensure_ascii=False))
