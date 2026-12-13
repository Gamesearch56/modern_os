"""Printers for Settings → Printers and the print dialogs (scripts/printers.sh).

    status                     JSON: CUPS there and running, printers, default, jobs
    discover                   JSON: printers on the network or USB not added yet
    add NAME URI [INFO]        add a driverless printer (asks for the password)
    remove NAME                remove a printer (asks for the password)
    default NAME               this user's default printer
    test NAME                  print the CUPS test page
    cancel JOB                 cancel one of your print jobs
    print FILE PRINTER COPIES SIDES COLOR PAGES [TITLE]
                               print a file; SIDES one|long|short, COLOR
                               color|mono, PAGES "" or like 1-3,5. FILE "-"
                               prints the text on stdin (the text editor's
                               unsaved text), named TITLE
    setup                      install and start the print service (password)

Every answer is one JSON object on stdout. Nothing here runs a shell:
the CUPS tools get fixed argv, names and addresses are checked first,
and the two admin changes plus setup are the only pkexec calls.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,62}$")
# Driverless (IPP Everywhere) queues: IPP, IPPS, DNS-SD, and IPP over USB
# (ipp-usb serves USB printers as ipp://localhost:60000...).
URI_RE = re.compile(r"^(ipps?|dnssd)://[^\s'\"`;|&<>\\]{1,400}$")
HOST_RE = re.compile(r"^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?(:[0-9]{1,5})?$|^\[[0-9A-Fa-f:]{2,39}\](:[0-9]{1,5})?$")
PAGES_RE = re.compile(r"^[0-9]{1,5}(-[0-9]{1,5})?(,[0-9]{1,5}(-[0-9]{1,5})?){0,31}$")
JOB_RE = re.compile(r"^[A-Za-z0-9_.-]{1,64}-[0-9]{1,9}$|^[0-9]{1,9}$")
SIDES = {"one": "one-sided", "long": "two-sided-long-edge", "short": "two-sided-short-edge"}
COLOR = {"color": "color", "mono": "monochrome"}
SETUP_PACKAGES = ["cups", "cups-filters", "ghostscript", "avahi", "nss-mdns", "ipp-usb"]
TEST_PAGE = "/usr/share/cups/data/testprint"
TOOL_DIR = os.environ.get("MODERN_PRINT_BIN", "/usr/bin")
PKEXEC = os.environ.get("MODERN_PRINT_PKEXEC", "/usr/bin/pkexec")
ENV = dict(os.environ, LC_ALL="C", LANG="C")
CMD = ""


def tool(name):
    return os.path.join(TOOL_DIR, name)


def run(argv, timeout=20):
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, env=ENV)
        return p.returncode, p.stdout, p.stderr.strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        return 127, "", str(e)


def out(obj):
    print(json.dumps(obj, ensure_ascii=False))


LOG = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                   "modern", "printers.log")


def log(line):
    """One line per failure, for Settings → Report a problem (printing.txt)."""
    try:
        os.makedirs(os.path.dirname(LOG), exist_ok=True)
        if os.path.exists(LOG) and os.path.getsize(LOG) > 200000:
            os.replace(LOG, LOG + ".1")
        with open(LOG, "a", encoding="utf-8") as f:
            f.write("%s %s\n" % (time.strftime("%Y-%m-%dT%H:%M:%S"), line.replace("\n", " | ")[:600]))
    except OSError:
        pass


def fail(msg, **extra):
    log("%s failed: %s %s" % (CMD, msg, extra.get("detail", "")))
    out(dict({"ok": False, "error": msg}, **extra))
    return 1


def have_cups():
    return all(os.access(tool(t), os.X_OK) for t in ("lpstat", "lp", "lpadmin"))


def status():
    if not have_cups():
        return out({"cups": False, "running": False, "printers": [], "default": "", "jobs": []}) or 0
    code, text, _ = run([tool("lpstat"), "-r"])
    running = code == 0 and "is running" in text and "not running" not in text
    printers, by_name = [], {}
    if running:
        _, text, _ = run([tool("lpstat"), "-l", "-p"])
        cur = None
        for line in text.splitlines():
            m = re.match(r"^printer (\S+) (?:is (idle)|now (printing)|(disabled))", line)
            if m:
                state = m.group(2) or m.group(3) or m.group(4)
                cur = {"name": m.group(1), "state": state, "info": "", "location": "", "uri": "", "accepting": True}
                printers.append(cur)
                by_name[cur["name"]] = cur
                continue
            if cur is None:
                continue
            m = re.match(r"^\s+(Description|Location):\s*(.*)$", line)
            if m:
                cur["info" if m.group(1) == "Description" else "location"] = m.group(2).strip()
        _, text, _ = run([tool("lpstat"), "-v"])
        for line in text.splitlines():
            m = re.match(r"^device for (\S+):\s*(\S+)", line)
            if m and m.group(1) in by_name:
                by_name[m.group(1)]["uri"] = m.group(2)
        _, text, _ = run([tool("lpstat"), "-a"])
        for line in text.splitlines():
            m = re.match(r"^(\S+) (not )?accepting", line)
            if m and m.group(1) in by_name:
                by_name[m.group(1)]["accepting"] = not m.group(2)
    default = ""
    if running:
        _, text, _ = run([tool("lpstat"), "-d"])
        m = re.search(r"destination:\s*(\S+)", text)
        if m and m.group(1) in by_name:
            default = m.group(1)
    jobs = []
    if running:
        _, text, _ = run([tool("lpstat"), "-o"])
        for line in text.splitlines():
            parts = line.split()
            if len(parts) >= 3 and JOB_RE.match(parts[0]):
                printer = parts[0].rsplit("-", 1)[0]
                jobs.append({"id": parts[0], "printer": printer, "user": parts[1], "size": parts[2]})
    for p in printers:
        p["default"] = p["name"] == default
    out({"cups": True, "running": running, "printers": printers, "default": default, "jobs": jobs})
    return 0


def queue_name(text):
    """A CUPS queue name from a printer's shown name."""
    name = re.sub(r"[^A-Za-z0-9_.-]+", "_", text or "").strip("_.-")[:62]
    return name if name and NAME_RE.match(name) else "Printer"


def discover():
    if not have_cups():
        return out({"cups": False, "found": []}) or 0
    known = set()
    _, text, _ = run([tool("lpstat"), "-v"])
    for line in text.splitlines():
        m = re.match(r"^device for \S+:\s*(\S+)", line)
        if m:
            known.add(m.group(1))
    found, seen = [], set()
    if os.access(tool("ippfind"), os.X_OK):
        # One line per printer: shown name, its IPP address, the model.
        code, text, _ = run([tool("ippfind"), "-T", "5", "_ipps._tcp", "_ipp._tcp",
                             "-x", "/usr/bin/printf", "%s\\t%s\\t%s\\n",
                             "{service_name}", "{service_uri}", "{txt_ty}", ";"], timeout=15)
        for line in text.splitlines():
            parts = line.split("\t")
            if len(parts) < 2 or not URI_RE.match(parts[1]):
                continue
            shown, uri = parts[0].strip(), parts[1].strip()
            model = parts[2].strip() if len(parts) > 2 else ""
            key = shown.lower()
            if key in seen or uri in known:
                continue
            seen.add(key)
            found.append({"name": queue_name(shown), "info": shown, "model": model, "uri": uri})
    out({"cups": True, "found": found})
    return 0


def admin(argv):
    if not os.access(PKEXEC, os.X_OK):
        return 127, "", "pkexec missing"
    return run([PKEXEC] + argv, timeout=120)


def add(name, uri, info=""):
    if not NAME_RE.match(name or ""):
        return fail("name")
    if not URI_RE.match(uri or ""):
        # A bare host or IP from the manual field: its standard IPP path.
        if HOST_RE.match(uri or ""):
            uri = "ipp://%s/ipp/print" % uri
        else:
            return fail("address")
    info = re.sub(r"[\x00-\x1f]", "", info or name)[:127]
    # lpadmin -p on an existing queue would rewrite it: a second printer
    # with the same shown name gets its own queue instead.
    _, text, _ = run([tool("lpstat"), "-v"])
    taken = set(re.findall(r"^device for (\S+):", text, re.M))
    base, n = name[:58], 2
    while name in taken:
        name = "%s_%d" % (base, n)
        n += 1
    code, _, err = admin([tool("lpadmin"), "-p", name, "-E", "-v", uri, "-m", "everywhere", "-D", info])
    if code != 0:
        return fail("add", detail=err[-300:])
    _, text, _ = run([tool("lpstat"), "-d"])
    if "no system default" in text:
        run([tool("lpoptions"), "-d", name])
    out({"ok": True, "name": name})
    return 0


def remove(name):
    if not NAME_RE.match(name or ""):
        return fail("name")
    code, _, err = admin([tool("lpadmin"), "-x", name])
    if code != 0:
        return fail("remove", detail=err[-300:])
    out({"ok": True})
    return 0


def set_default(name):
    if not NAME_RE.match(name or ""):
        return fail("name")
    code, _, err = run([tool("lpoptions"), "-d", name])
    return (out({"ok": True}) or 0) if code == 0 else fail("default", detail=err[-300:])


def submit(argv):
    code, text, err = run(argv, timeout=60)
    if code != 0:
        return fail("print", detail=err[-300:])
    m = re.search(r"request id is (\S+)", text)
    out({"ok": True, "job": m.group(1) if m else ""})
    return 0


def test(name):
    if not NAME_RE.match(name or ""):
        return fail("name")
    if not os.path.isfile(TEST_PAGE):
        return fail("testpage")
    return submit([tool("lp"), "-d", name, "-t", "Test page", TEST_PAGE])


def cancel(job):
    if not JOB_RE.match(job or ""):
        return fail("job")
    code, _, err = run([tool("cancel"), job])
    return (out({"ok": True}) or 0) if code == 0 else fail("cancel", detail=err[-300:])


def print_file(path, printer, copies, sides, color, pages, title=""):
    if not NAME_RE.match(printer or ""):
        return fail("name")
    if path == "-":
        return print_stdin(printer, copies, sides, color, pages, title)
    path = os.path.realpath(path or "")
    if not os.path.isfile(path) or not os.access(path, os.R_OK):
        return fail("file")
    try:
        n = int(copies)
    except ValueError:
        return fail("copies")
    if not 1 <= n <= 99:
        return fail("copies")
    if sides not in SIDES or color not in COLOR:
        return fail("options")
    title = re.sub(r"[\x00-\x1f]", "", title or os.path.basename(path))[:120]
    argv = [tool("lp"), "-d", printer, "-n", str(n), "-t", title,
            "-o", "sides=" + SIDES[sides], "-o", "print-color-mode=" + COLOR[color], "-o", "fit-to-page"]
    if pages:
        if not PAGES_RE.match(pages):
            return fail("pages")
        argv += ["-o", "page-ranges=" + pages]
    # "--" keeps a file named like an option a file.
    return submit(argv + ["--", path])


def print_stdin(printer, copies, sides, color, pages, title):
    data = sys.stdin.buffer.read(20000001)
    if len(data) > 20000000:
        return fail("file")
    # lp copies the file into the spool before it answers, so the private
    # copy goes away right after.
    fd, tmp = tempfile.mkstemp(prefix="print-", suffix=".txt",
                               dir=os.environ.get("XDG_RUNTIME_DIR") or None)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        return print_file(tmp, printer, copies, sides, color, pages, title or "Text")
    finally:
        os.unlink(tmp)


# Fixed, no input: packages, the two services, and mDNS names (*.local)
# in nsswitch so network printers resolve. Runs once under pkexec.
SETUP_SCRIPT = r"""
set -eu
pacman -S --noconfirm --needed %s
systemctl enable --now cups.socket avahi-daemon.service
systemctl enable --now ipp-usb.service 2>/dev/null || true
if ! grep -q 'mdns_minimal' /etc/nsswitch.conf; then
    cp /etc/nsswitch.conf /etc/nsswitch.conf.before-printing
    sed -i -E '/^hosts:/{/mdns/!s/(resolve|dns)/mdns_minimal [NOTFOUND=return] \1/}' /etc/nsswitch.conf
fi
""" % " ".join(SETUP_PACKAGES)


def setup():
    code, _, err = admin(["/usr/bin/bash", "-c", SETUP_SCRIPT, "modern-printing-setup"])
    return (out({"ok": True}) or 0) if code == 0 else fail("setup", detail=err[-300:])


def main(argv):
    cmd, args = (argv[0], argv[1:]) if argv else ("", [])
    table = {
        "status": (status, 0), "discover": (discover, 0), "add": (add, 2), "remove": (remove, 1),
        "default": (set_default, 1), "test": (test, 1), "cancel": (cancel, 1),
        "print": (print_file, 6), "setup": (setup, 0),
    }
    if cmd not in table:
        sys.stderr.write(__doc__)
        return 2
    global CMD
    CMD = cmd
    fn, need = table[cmd]
    most = {"add": 3, "print": 7}.get(cmd, need)
    if not need <= len(args) <= most:
        sys.stderr.write(__doc__)
        return 2
    return fn(*args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
