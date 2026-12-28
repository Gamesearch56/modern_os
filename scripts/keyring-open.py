#!/usr/bin/env python3
"""Lets the login keyring open without a password.

Automatic login types no password, so GNOME Keyring stays locked and the
first app that needs it (Proton VPN) asks at every start. This gives the
"login" keyring an empty password; GNOME Keyring then opens it by itself.
What is stored in it stays. keyring-login.sh keeps it that way while
automatic login is on, and signing in by password locks it again once it
is off.

The current password comes from stdin, or is asked for in a terminal.
Exit 0 done, 1 wrong password, 2 anything else.
"""

import getpass
import os
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

BUS = "org.freedesktop.secrets"
ROOT = "/org/freedesktop/secrets"
LOGIN = ROOT + "/collection/login"
# The only call that changes a password without GNOME's own dialogs.
# Seahorse and gnome-keyring's tools use it as well.
CHANGE = "org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface"


def main() -> int:
    if sys.stdin.isatty():
        password = getpass.getpass("Password of the keyring: ")
    else:
        password = sys.stdin.readline().rstrip("\n")
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)

    def call(iface: str, method: str, args: GLib.Variant) -> GLib.Variant:
        return bus.call_sync(BUS, ROOT, iface, method, args, None, Gio.DBusCallFlags.NONE, 15000, None)

    session = call(
        "org.freedesktop.Secret.Service", "OpenSession",
        GLib.Variant("(sv)", ("plain", GLib.Variant("s", ""))),
    ).unpack()[1]
    old = (session, b"", password.encode(), "text/plain")
    new = (session, b"", b"", "text/plain")
    try:
        call(CHANGE, "ChangeWithMasterPassword", GLib.Variant("(o(oayays)(oayays))", (LOGIN, old, new)))
    except GLib.Error as error:
        if "org.gnome.keyring.Error.Denied" in str(error.message):
            print("keyring-open: wrong password", file=sys.stderr)
            return 1
        raise
    return 0


if __name__ == "__main__":
    os.umask(0o077)
    try:
        sys.exit(main())
    except (GLib.Error, KeyboardInterrupt, EOFError) as error:
        print(f"keyring-open: {error}", file=sys.stderr)
        sys.exit(2)
