#!/usr/bin/python3
"""Lets the login keyring open by itself, or gives it the login password.

Usage: keyring-open.py [--lock|--unlock]

Automatic login types no password, so GNOME Keyring stays locked and the
first app that needs it (Proton VPN) asks at every start. Without an
argument this gives the "login" keyring a random key as its password and
keeps the key in modern-open.key beside it; --unlock opens the keyring with
it at the start of a session (modern-launch, autostart.lua). An empty
password would need no key, but GNOME Keyring then writes a text file it
cannot read back once a secret holds a line break (lib/keyring_text.py).
--unlock moves what such a file still holds into an encrypted keyring.

The current password comes from stdin, or is asked for in a terminal.
With --lock it is the new one, and has to be the login password: signing in
hands that one to the keyring, and keyring-login.sh starts a new, empty
keyring when it does not fit.
Exit 0 done, 1 wrong password, 2 anything else, 3 the installed
keyring-login.sh is older than the key and would remove the keyring.
"""

import fcntl
import getpass
import os
import pwd
import secrets
import shutil
import subprocess
import sys
from pathlib import Path

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
from keyring_text import is_text, read_items  # noqa: E402

BUS = "org.freedesktop.secrets"
ROOT = "/org/freedesktop/secrets"
LOGIN = ROOT + "/collection/login"
SERVICE = "org.freedesktop.Secret.Service"
COLLECTION = "org.freedesktop.Secret.Collection"
# The only calls that take a password without GNOME's own dialogs.
# Seahorse and gnome-keyring's tools use them as well.
INTERNAL = "org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface"

FOLDER = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "keyrings"
FILE = FOLDER / "login.keyring"
KEY = FOLDER / "modern-open.key"
# The next key, until the keyring has it.
KEY_NEW = FOLDER / "modern-open.key.new"
GREETD_SCRIPT = Path(os.environ.get("MODERN_KEYRING_LOGIN") or "/usr/lib/modern/keyring-login.sh")


def is_login_password(password: str) -> bool:
    """Asks the helper pam_unix uses. It answers only for one's own account."""
    helper = shutil.which("unix_chkpwd", path="/usr/bin:/usr/sbin:/sbin")
    if not helper:
        return False
    user = pwd.getpwuid(os.getuid()).pw_name
    return subprocess.run([helper, user, "nonull"], input=password.encode() + b"\0", check=False).returncode == 0


def knows_key() -> bool:
    """An older keyring-login.sh removes a keyring the typed password does not open."""
    try:
        return KEY.name in GREETD_SCRIPT.read_text(errors="replace")
    except OSError:
        return True


def denied(error: GLib.Error) -> bool:
    return "org.gnome.keyring.Error.Denied" in str(error.message)


class Keyring:
    def __init__(self):
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        self.session = self.call(ROOT, SERVICE, "OpenSession", "(sv)", ("plain", GLib.Variant("s", "")))[1]

    def call(self, path, iface, method, kind, args):
        return self.bus.call_sync(
            BUS, path, iface, method, GLib.Variant(kind, args), None, Gio.DBusCallFlags.NONE, 15000, None
        ).unpack()

    def secret(self, value: bytes):
        return (self.session, b"", value, "text/plain")

    def change(self, old: str, new: str):
        self.call(ROOT, INTERNAL, "ChangeWithMasterPassword", "(o(oayays)(oayays))",
                  (LOGIN, self.secret(old.encode()), self.secret(new.encode())))

    def unlock(self, password: str):
        self.call(ROOT, INTERNAL, "UnlockWithMasterPassword", "(o(oayays))", (LOGIN, self.secret(password.encode())))

    def paths(self):
        return self.call(ROOT, "org.freedesktop.DBus.Properties", "Get", "(ss)", (SERVICE, "Collections"))[0]

    def create(self, password: str):
        made = self.call(ROOT, INTERNAL, "CreateWithMasterPassword", "(a{sv}(oayays))",
                         ({COLLECTION + ".Label": GLib.Variant("s", "login")}, self.secret(password.encode())))[0]
        if made != LOGIN:
            raise GLib.Error(f"the new keyring is {made}")
        self.call(ROOT, SERVICE, "SetAlias", "(so)", ("default", LOGIN))

    def add(self, item):
        self.call(LOGIN, COLLECTION, "CreateItem", "(a{sv}(oayays)b)", ({
            "org.freedesktop.Secret.Item.Label": GLib.Variant("s", item["label"]),
            "org.freedesktop.Secret.Item.Attributes": GLib.Variant("a{ss}", item["attributes"]),
        }, self.secret(item["secret"]), True))

    def drop(self, name: str):
        """Forgets a keyring, also one the daemon could not load."""
        path = f"{ROOT}/collection/{name}"
        if path in self.paths():
            self.call(path, COLLECTION, "Delete", "()", ())
        (FOLDER / f"{name}.keyring").unlink(missing_ok=True)


def new_key() -> str:
    key = secrets.token_hex(32)
    KEY_NEW.write_text(key + "\n")
    return key


def from_text(ring: Keyring):
    """The text file's items, in an encrypted keyring with a key."""
    names = ["login"]
    try:
        default = (FOLDER / "default").read_text().strip()
    except OSError:
        default = ""
    # "Default" is what apps ask to create once login no longer loads. It
    # is the newer one, so its items go in last and win.
    if default and "/" not in default and default != "login" and is_text(FOLDER / f"{default}.keyring"):
        names.append(default)
    items = [item for name in names for item in read_items(FOLDER / f"{name}.keyring")]
    kept = [FOLDER / f"{name}.keyring.old" for name in names]
    for name, copy in zip(names, kept):
        shutil.copyfile(FOLDER / f"{name}.keyring", copy)
    key = new_key()
    for name in names:
        ring.drop(name)
    ring.create(key)
    KEY_NEW.replace(KEY)
    for item in items:
        ring.add(item)
    for copy in kept:
        copy.unlink()


def unlock() -> int:
    text = is_text(FILE)
    if not text and not KEY.exists() and not KEY_NEW.exists():
        return 0
    if not knows_key():
        return 3
    ring = Keyring()
    if text:
        from_text(ring)
        return 0
    if not FILE.exists():
        # Automatic login was chosen before the first start (autologin-apply.sh).
        ring.create(new_key())
        KEY_NEW.replace(KEY)
        return 0
    for path in (KEY, KEY_NEW):
        if not path.exists():
            continue
        try:
            ring.unlock(path.read_text().strip())
        except GLib.Error as error:
            if not denied(error):
                raise
            continue
        if path == KEY_NEW:
            KEY_NEW.replace(KEY)
        return 0
    # It got another password since. Without the key Settings offers to
    # open it again, and signing in by password unlocks it as usual.
    KEY.unlink(missing_ok=True)
    KEY_NEW.unlink(missing_ok=True)
    return 1


def main() -> int:
    mode = sys.argv[1] if len(sys.argv) == 2 else ""
    if len(sys.argv) > 2 or mode not in ("", "--lock", "--unlock"):
        print("usage: keyring-open.py [--lock|--unlock]", file=sys.stderr)
        return 2
    lock = mode == "--lock"
    password = ""
    if mode != "--unlock":
        if sys.stdin.isatty():
            password = getpass.getpass("Login password: " if lock else "Password of the keyring: ")
        else:
            password = sys.stdin.readline().rstrip("\n")
        if lock and not is_login_password(password):
            return 1
    FOLDER.mkdir(mode=0o700, parents=True, exist_ok=True)
    with open(FOLDER / ".modern-open.lock", "w") as guard:
        # Several apps start at once: one of them opens it, the others wait.
        fcntl.flock(guard, fcntl.LOCK_EX)
        if mode == "--unlock" or is_text(FILE):
            code = unlock()
            if code or not lock:
                return code
        ring = Keyring()
        if lock:
            ring.change(KEY.read_text().strip(), password)
            KEY.unlink()
            KEY_NEW.unlink(missing_ok=True)
        elif not knows_key():
            return 3
        else:
            try:
                ring.change(password, new_key())
            except GLib.Error as error:
                if denied(error):
                    KEY_NEW.unlink()
                raise
            KEY_NEW.replace(KEY)
    return 0


if __name__ == "__main__":
    os.umask(0o077)
    messages = {1: "wrong password", 3: "update ModernOS first, the installed sign-in would remove the keyring"}
    try:
        result = main()
    except GLib.Error as problem:
        result = 1 if denied(problem) else 2
        if result == 2:
            print(f"keyring-open: {problem.message}", file=sys.stderr)
    except (OSError, ValueError, KeyboardInterrupt, EOFError) as problem:
        print(f"keyring-open: {problem}", file=sys.stderr)
        result = 2
    if result in messages:
        print(f"keyring-open: {messages[result]}", file=sys.stderr)
    sys.exit(result)
