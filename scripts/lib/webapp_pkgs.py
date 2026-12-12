"""Web apps as App Store packages (install/webapps/*.desktop).

A web app is "webapp-<id>" in the store: its launcher entry is copied to
~/.local/share/applications to install it (scripts/webapps.sh), and
removed to uninstall it. No pacman, no password. The pkg-*.sh scripts
call this for every name that starts with "webapp-".

    webapp_pkgs.py info NAME...     JSON rows like pkg-info.sh
    webapp_pkgs.py detail NAME      JSON object like pkg-detail.sh
    webapp_pkgs.py installed        JSON names of the installed ones
    webapp_pkgs.py is NAME          exit 0 when NAME is a known web app
"""
import json
import os
import sys

PREFIX = "webapp-"
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.environ.get("WEBAPPS_DIR") or os.path.normpath(os.path.join(HERE, "..", "..", "install", "webapps"))
APPS = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "applications")


def _entry(app):
    path = os.path.join(SRC, app + ".desktop")
    out = {}
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                if "=" in line and not line.startswith("#"):
                    k, _, v = line.rstrip("\n").partition("=")
                    out.setdefault(k.strip(), v.strip())
    except OSError:
        return None
    return out


def _app(name):
    if not name.startswith(PREFIX):
        return None
    app = name[len(PREFIX):]
    if not app or "/" in app or app.startswith("."):
        return None
    return app


def _row(name):
    app = _app(name)
    e = _entry(app) if app else None
    if e is None:
        return None
    url = e.get("Exec", "").split("--app=", 1)[-1].split()[0] if "--app=" in e.get("Exec", "") else ""
    return {
        "name": name,
        "repo": "web",
        "version": "web",
        "desc": e.get("Comment", ""),
        "installed": os.path.isfile(os.path.join(APPS, app + ".desktop")),
        "url": url,
        "app": app,
    }


def main(argv):
    cmd = argv[0] if argv else ""
    if cmd == "info":
        print(json.dumps([r for r in (_row(n) for n in argv[1:]) if r], ensure_ascii=False))
        return 0
    if cmd == "detail" and len(argv) == 2:
        r = _row(argv[1])
        if not r:
            print("{}")
            return 3
        r.update({"licenses": "", "groups": "", "depends": [], "optdepends": [], "isize": "",
                  "packager": "", "builddate": "", "localVersion": "web",
                  "desktop": [r["app"]] if r["installed"] else []})
        print(json.dumps(r, ensure_ascii=False))
        return 0
    if cmd == "installed":
        names = sorted(PREFIX + f[:-8] for f in os.listdir(SRC) if f.endswith(".desktop")
                       and os.path.isfile(os.path.join(APPS, f)))
        print(json.dumps(names))
        return 0
    if cmd == "is" and len(argv) == 2:
        return 0 if _row(argv[1]) else 1
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
