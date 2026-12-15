"""Phone Connect (Settings → Smartphone) over KDE Connect.

    phone.py list                      every known device, one JSON array
    phone.py pair|unpair|ring|ping|browse ID
    phone.py share ID PATH
    phone.py refresh                   look for devices on the network
    phone.py plugin ID NAME on|off
    phone.py commands                  PC commands the phone can run (JSON)
    phone.py set-commands JSON         replace them on every paired device

Devices come from kdeconnect-cli; battery, type, plugins and the plugins
the phone supports (its app's capabilities) from the daemon over D-Bus
(busctl). The commands live in each device's
kdeconnect_runcommand config (QSettings, @ByteArray JSON), so commands set
up earlier in KDE Connect's own settings show up here too.
"""
import json
import os
import re
import subprocess
import sys
import uuid

BUS = "org.kde.kdeconnect"
PLUGINS = [
    "kdeconnect_clipboard",
    "kdeconnect_notifications",
    "kdeconnect_mpriscontrol",
    "kdeconnect_share",
    "kdeconnect_runcommand",
    "kdeconnect_battery",
    "kdeconnect_findmyphone",
    "kdeconnect_ping",
    "kdeconnect_sftp",
]
SAFE_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")


def run(args, timeout=6):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return p.returncode, p.stdout
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""


def busctl(*args):
    code, out = run(["busctl", "--user"] + list(args))
    return out.strip() if code == 0 else ""


def prop(path, iface, name):
    """busctl get-property: 'i 87' / 'b true' / 's "phone"' -> value."""
    out = busctl("get-property", BUS, path, iface, name)
    m = re.match(r'^(\w)\s+(.*)$', out)
    if not m:
        return None
    kind, raw = m.groups()
    if kind == "b":
        return raw == "true"
    if kind in "iuxtn":
        try:
            return int(raw)
        except ValueError:
            return None
    if kind == "s":
        return raw[1:-1] if raw.startswith('"') else raw
    return None


def prop_list(path, iface, name):
    """busctl get-property for a string list: 'as 2 "a" "b"' -> ["a", "b"]."""
    out = busctl("get-property", BUS, path, iface, name)
    if not out.startswith("as "):
        return []
    return re.findall(r'"([^"]*)"', out)


def dev_path(ident):
    return "/modules/kdeconnect/devices/" + ident


def plugin_on(ident, name):
    out = busctl("call", BUS, dev_path(ident), "org.kde.kdeconnect.device", "isPluginEnabled", "s", name)
    return out == "b true"


def set_plugin(ident, name, on):
    busctl("call", BUS, dev_path(ident), "org.kde.kdeconnect.device",
           "setPluginEnabled", "sb", name, "true" if on else "false")


LINE = re.compile(r"^-\s+(.*):\s+([A-Za-z0-9_-]+)\s+\((.*)\)\s*$")


def dbus_ids():
    """Known device ids from the daemon: 'as 2 "a" "b"'."""
    out = busctl("call", BUS, "/modules/kdeconnect", "org.kde.kdeconnect.daemon",
                 "devices", "bb", "false", "false")
    return [x for x in re.findall(r'"([^"]*)"', out) if SAFE_ID.match(x)]


def cli_devices():
    """Fallback: '- Pixel 8: abc_123 (paired and reachable)'."""
    code, out = run(["kdeconnect-cli", "--list-devices"])
    found = {}
    for line in out.splitlines():
        m = LINE.match(line.strip())
        if not m:
            continue
        name, ident, state = m.groups()
        state = state.lower()
        found[ident] = {"name": name,
                        "paired": "paired" in state and "unpaired" not in state,
                        "reachable": "reachable" in state and "unreachable" not in state}
    return found


def devices():
    cli = cli_devices()
    ids = dbus_ids()
    for ident in cli:
        if ident not in ids:
            ids.append(ident)
    found = []
    iface = "org.kde.kdeconnect.device"
    for ident in ids:
        base = cli.get(ident, {})
        name = prop(dev_path(ident), iface, "name") or base.get("name") or ident
        paired = prop(dev_path(ident), iface, "isPaired")
        if paired is None:
            state = prop(dev_path(ident), iface, "pairState")
            paired = state == 3 if isinstance(state, int) else base.get("paired", False)
        reachable = prop(dev_path(ident), iface, "isReachable")
        if reachable is None:
            reachable = base.get("reachable", False)
        d = {"id": ident, "name": name, "paired": bool(paired), "reachable": bool(reachable),
             "type": prop(dev_path(ident), iface, "type") or "smartphone"}
        if d["paired"] and d["reachable"]:
            charge = prop(dev_path(ident) + "/battery", "org.kde.kdeconnect.device.battery", "charge")
            if isinstance(charge, int) and charge >= 0:
                d["battery"] = charge
                d["charging"] = bool(prop(dev_path(ident) + "/battery",
                                          "org.kde.kdeconnect.device.battery", "isCharging"))
        if d["paired"]:
            d["plugins"] = {p: plugin_on(ident, p) for p in PLUGINS}
            # What the phone said it can do when it connected (its app's
            # capabilities): an iPhone has no file browsing, for one.
            # Empty while unknown; the shell then offers everything.
            supported = prop_list(dev_path(ident), iface, "supportedPlugins")
            if supported:
                d["supported"] = [p for p in PLUGINS if p in supported]
        found.append(d)
    # Connected first, then paired, then the rest, each by name.
    found.sort(key=lambda d: (not (d["paired"] and d["reachable"]), not d["paired"], d["name"].lower()))
    return found


def config_home():
    return os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")


def command_file(ident):
    return os.path.join(config_home(), "kdeconnect", ident, "kdeconnect_runcommand", "config")


def read_commands(path):
    """{"id": {"name", "command"}} from a QSettings file, or {}."""
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return {}
    for line in text.splitlines():
        if not line.startswith("commands="):
            continue
        raw = line[len("commands="):].strip()
        if raw.startswith('"') and raw.endswith('"'):
            raw = raw[1:-1].replace('\\"', '"').replace("\\\\", "\\")
        if raw.startswith("@ByteArray(") and raw.endswith(")"):
            raw = raw[len("@ByteArray("):-1]
        try:
            data = json.loads(raw or "{}")
        except ValueError:
            return {}
        return data if isinstance(data, dict) else {}
    return {}


def write_commands(path, cmds):
    value = "@ByteArray(" + json.dumps(cmds, ensure_ascii=False, separators=(",", ":")) + ")"
    quoted = '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'
    lines = []
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.read().splitlines()
    except OSError:
        pass
    out, in_general, done = [], False, False
    for line in lines:
        if line.startswith("["):
            if in_general and not done:
                out.append("commands=" + quoted)
                done = True
            in_general = line.strip() == "[General]"
        if in_general and line.startswith("commands="):
            if not done:
                out.append("commands=" + quoted)
                done = True
            continue
        out.append(line)
    if not done:
        if not any(l.strip() == "[General]" for l in out):
            out.append("[General]")
        out.append("commands=" + quoted)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    os.replace(tmp, path)


def paired_ids():
    base = os.path.join(config_home(), "kdeconnect")
    ids = set()
    for d in devices():
        if d["paired"]:
            ids.add(d["id"])
    # Paired phones that are away right now keep their own folder.
    try:
        for name in os.listdir(base):
            if SAFE_ID.match(name) and os.path.isdir(os.path.join(base, name)):
                ids.add(name)
    except OSError:
        pass
    return sorted(ids)


def commands():
    """The list from the first device that has one: [{id, name, command}]."""
    for ident in paired_ids():
        cmds = read_commands(command_file(ident))
        if cmds:
            return [{"id": k, "name": str(v.get("name", "")), "command": str(v.get("command", ""))}
                    for k, v in cmds.items() if isinstance(v, dict)]
    return []


def set_commands(items):
    # A command keeps its id, so shortcuts to it on the phone keep working.
    # The phone picks its own order; there is no way to set it from here.
    cmds = {}
    for it in items:
        name = str(it.get("name", "")).strip()
        command = str(it.get("command", "")).strip()
        if not name or not command:
            continue
        key = str(it.get("id") or "")
        if not re.match(r"^[A-Za-z0-9{}_-]{1,64}$", key) or key in cmds:
            key = uuid.uuid4().hex
        cmds[key] = {"name": name, "command": command}
    for ident in paired_ids():
        write_commands(command_file(ident), cmds)
        # Reloading the plugin sends the new list to the phone.
        if plugin_on(ident, "kdeconnect_runcommand"):
            set_plugin(ident, "kdeconnect_runcommand", False)
            set_plugin(ident, "kdeconnect_runcommand", True)


def browse(ident):
    """Mount the phone (sshfs) and print where: {"path"}; or {"missing"} /
    {"error"}. The shell opens the path in its own file manager."""
    if not any(os.access(os.path.join(d, "sshfs"), os.X_OK)
               for d in os.environ.get("PATH", "").split(os.pathsep) if d):
        print(json.dumps({"missing": ["sshfs"]}))
        return 3
    path = dev_path(ident) + "/sftp"
    iface = "org.kde.kdeconnect.device.sftp"
    ok = busctl("call", BUS, path, iface, "mountAndWait") == "b true"
    if not ok:
        err = busctl("call", BUS, path, iface, "getMountError")
        m = re.match(r'^s\s+"(.*)"$', err)
        why = m.group(1) if m else ""
        # A locked phone does not answer: Android stops the app's file
        # server in the background ("device not responding").
        quiet = not why or re.search(r"respond|timed? ?out", why, re.I)
        print(json.dumps({"error": why, "locked": bool(quiet)}, ensure_ascii=False))
        return 1
    where = busctl("call", BUS, path, iface, "mountPoint")
    m = re.match(r'^s\s+"(.*)"$', where)
    root = m.group(1) if m else ""
    # The phone's own storage ("Internal storage") rather than the bare mount.
    dirs = busctl("call", BUS, path, iface, "getDirectories")
    found = re.findall(r'"(/[^"]+)"', dirs)
    target = next((d for d in found if root and d.startswith(root)), root)
    if not target:
        print(json.dumps({"error": ""}))
        return 1
    print(json.dumps({"path": target}, ensure_ascii=False))
    return 0


def main(argv):
    if not argv:
        return 2
    cmd, rest = argv[0], argv[1:]
    if cmd == "list":
        print(json.dumps(devices(), ensure_ascii=False))
        return 0
    if cmd == "commands":
        print(json.dumps(commands(), ensure_ascii=False))
        return 0
    if cmd == "set-commands" and len(rest) == 1:
        set_commands(json.loads(rest[0]))
        print(json.dumps(commands(), ensure_ascii=False))
        return 0
    if cmd == "refresh":
        return run(["kdeconnect-cli", "--refresh"])[0]
    if not rest or not SAFE_ID.match(rest[0]):
        return 2
    ident = rest[0]
    if cmd in ("pair", "unpair", "ring", "ping"):
        return run(["kdeconnect-cli", "-d", ident, "--" + cmd])[0]
    if cmd == "share" and len(rest) == 2:
        return run(["kdeconnect-cli", "-d", ident, "--share", rest[1]], timeout=30)[0]
    if cmd == "browse":
        return browse(ident)
    if cmd == "plugin" and len(rest) == 3 and rest[1] in PLUGINS:
        set_plugin(ident, rest[1], rest[2] == "on")
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
