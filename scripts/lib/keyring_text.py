"""Reads a GNOME keyring that was stored without a password.

GNOME Keyring writes such a keyring as a text file, but does not escape a
line break inside a secret. Proton's sign-in holds some, so after the next
start the file no longer loads. This reader takes such a file as well.
"""

import json
import re

GROUP = re.compile(r"^\[(\d+)(:attribute\d+|:acl\d+)?\]$")
ENTRY = re.compile(r"^([a-z-]+)=(.*)$", re.S)
STAMP = re.compile(r"^[mc]time=\d+$")
ESCAPES = {"s": " ", "n": "\n", "t": "\t", "r": "\r", "\\": "\\"}


def is_text(path) -> bool:
    try:
        with open(path, "rb") as handle:
            return handle.read(9) == b"[keyring]"
    except OSError:
        return False


def _unescape(value: str) -> str:
    return re.sub(r"\\(.)", lambda m: ESCAPES.get(m.group(1), m.group(0)), value)


def _mend(secret: str) -> str:
    """JSON cannot hold a bare line break: there it was a "\\n" once."""
    if "\n" not in secret:
        return secret
    try:
        json.loads(secret)
        return secret
    except ValueError:
        pass
    mended = secret.replace("\n", "\\n")
    try:
        json.loads(mended)
        return mended
    except ValueError:
        return secret


def read_items(path) -> list:
    """[{label, secret (bytes), attributes}], items without a secret left out."""
    with open(path, encoding="utf-8", errors="surrogateescape", newline="\n") as handle:
        lines = handle.read().split("\n")
    items, item, attribute, in_secret = {}, None, None, False
    for line in lines:
        if in_secret and not STAMP.match(line):
            item["secret"] += "\n" + line
            continue
        in_secret = False
        group = GROUP.match(line)
        if group:
            item = items.setdefault(int(group[1]), {"label": "", "secret": None, "attributes": []})
            attribute = None
            if (group[2] or "").startswith(":attribute"):
                attribute = {}
                item["attributes"].append(attribute)
            elif group[2]:
                attribute = {}
            continue
        entry = ENTRY.match(line)
        if item is None or not entry:
            continue
        key, value = entry[1], entry[2]
        if attribute is not None:
            attribute[key] = _unescape(value)
        elif key == "display-name":
            item["label"] = _unescape(value)
        elif key == "secret":
            item["secret"], in_secret = value, True
        elif key == "binary-secret":
            item["secret"] = bytes.fromhex(value)
    out = []
    for number in sorted(items):
        item = items[number]
        if item["secret"] is None:
            continue
        if isinstance(item["secret"], str):
            item["secret"] = _mend(item["secret"]).encode("utf-8", "surrogateescape")
        item["attributes"] = {a["name"]: a["value"] for a in item["attributes"] if "name" in a and "value" in a}
        out.append(item)
    return out
